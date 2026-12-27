import Foundation
import Observation

/// Structure of a PCM WAV file header (enough to find the audio payload).
struct WavLayout {
    var dataOffset: Int
    var channels: Int
    var sampleRate: Int
    var bits: Int

    private static func u16(_ d: Data, _ offset: Int) -> UInt16 {
        let base = d.startIndex + offset
        return UInt16(d[base]) | (UInt16(d[base + 1]) << 8)
    }

    private static func u32(_ d: Data, _ offset: Int) -> UInt32 {
        let base = d.startIndex + offset
        return UInt32(d[base])
            | (UInt32(d[base + 1]) << 8)
            | (UInt32(d[base + 2]) << 16)
            | (UInt32(d[base + 3]) << 24)
    }

    static func parse(_ d: Data) -> WavLayout? {
        guard d.count >= 44 else { return nil }
        func ascii(_ start: Int, _ length: Int) -> String {
            guard start + length <= d.count else { return "" }
            return String(decoding: d.subdata(in: start..<(start + length)), as: UTF8.self)
        }
        guard ascii(0, 4) == "RIFF", ascii(8, 4) == "WAVE" else { return nil }

        var pos = 12
        var channels = 1
        var rate = 48000
        var bits = 16

        while pos + 8 <= d.count {
            let id = ascii(pos, 4)
            let size = Int(u32(d, pos + 4))
            if id == "fmt " {
                if pos + 24 <= d.count {
                    channels = Int(u16(d, pos + 10))
                    rate = Int(u32(d, pos + 12))
                    bits = Int(u16(d, pos + 22))
                }
            } else if id == "data" {
                return WavLayout(dataOffset: pos + 8, channels: max(1, channels), sampleRate: max(1, rate), bits: max(8, bits))
            }
            pos += 8 + size + (size % 2)
        }
        return nil
    }
}

/// Records a phone call through `scrcpy` (VOICE_CALL source over USB) and converts to MP3.
@MainActor
@Observable
final class Recorder {
    enum Phase: Equatable {
        case idle
        case recording
        case converting
        case error(String)
    }

    static let shared = Recorder()

    var phase: Phase = .idle
    var elapsed: TimeInterval = 0
    var level: Double = 0
    var peak: Double = 0
    var statusNote: String = ""
    var onSaved: (() -> Void)?

    private(set) var scrcpyPath: String? = Shell.find("scrcpy")
    private(set) var ffmpegPath: String? = Shell.find("ffmpeg")

    private var process: Process?
    private var wavURL: URL?
    private var readOffset: UInt64 = 0
    private var dataOffset: Int = 0
    private var startDate: Date?
    private var meterTask: Task<Void, Never>?
    private var stopping = false
    private var sampleWindow = Data()
    private var bytesPerSecond = 192_000 // 48 kHz stereo 16-bit PCM by default
    private var lastDataAt: Date?
    private let windowSeconds: Double = 0.6
    private var meterTicks = 0
    private var dataTicks = 0

    let recordingsDir: URL = {
        let base = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PocoCallRecorder", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    var workDir: URL {
        recordingsDir.appendingPathComponent(".work", isDirectory: true)
    }

    var isRecording: Bool { phase == .recording }
    var isBusy: Bool { phase == .recording || phase == .converting }

    /// `scrcpy` and `ffmpeg` are required; report the first missing tool.
    var missingTool: String? {
        if scrcpyPath == nil && Shell.find("scrcpy") == nil { return "scrcpy" }
        if ffmpegPath == nil && Shell.find("ffmpeg") == nil { return "ffmpeg" }
        return nil
    }

    func refreshTools() {
        if scrcpyPath == nil { scrcpyPath = Shell.find("scrcpy") }
        if ffmpegPath == nil { ffmpegPath = Shell.find("ffmpeg") }
    }

    private static func hasAuthorizedDevice() async -> Bool {
        guard let adb = Shell.find("adb") else { return false }
        let result = await Shell.run(adb, ["devices"], timeout: 5)
        for line in result.out.split(separator: "\n").dropFirst() {
            // `adb devices` separates serial and state with a TAB, `adb devices -l` with spaces.
            let tokens = line.split(whereSeparator: { $0.isWhitespace })
            if tokens.count >= 2, tokens[1] == "device" { return true }
        }
        return false
    }

    func start() async {
        guard phase == .idle else { return }
        refreshTools()
        guard let scrcpy = scrcpyPath else {
            phase = .error("scrcpy не найден: brew install scrcpy")
            return
        }
        guard ffmpegPath != nil else {
            phase = .error("ffmpeg не найден: brew install ffmpeg")
            return
        }
        guard await Recorder.hasAuthorizedDevice() else {
            phase = .error("Телефон не подключён или отладка по USB не разрешена")
            return
        }
        try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        let stamp = formatter.string(from: Date())
        let wav = workDir.appendingPathComponent("call-\(stamp).wav")
        try? FileManager.default.removeItem(at: wav)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: scrcpy)
        proc.arguments = [
            "--no-video",
            "--no-control",
            "--no-playback",
            "--audio-source=voice-call",
            "--audio-codec=raw",
            "--record=\(wav.path)"
        ]
        proc.environment = Shell.environment()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        for pipe in [outPipe, errPipe] {
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    return
                }
                if let text = String(data: data, encoding: .utf8) {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { Log.write("scrcpy: \(trimmed)") }
                }
            }
        }

        do {
            try proc.run()
        } catch {
            phase = .error("Не удалось запустить scrcpy: \(error.localizedDescription)")
            return
        }

        process = proc
        wavURL = wav
        readOffset = 0
        dataOffset = 0
        sampleWindow.removeAll(keepingCapacity: true)
        bytesPerSecond = 192_000
        lastDataAt = nil
        meterTicks = 0
        dataTicks = 0
        stopping = false
        elapsed = 0
        level = 0
        peak = 0
        statusNote = ""
        startDate = Date()
        phase = .recording
        Log.write("recording started -> \(wav.path)")

        meterTask = Task { [weak self] in
            await self?.meterLoop()
        }
    }

    func stop() async {
        guard phase == .recording else { return }
        stopping = true
        meterTask?.cancel()
        meterTask = nil

        if let proc = process {
            if proc.isRunning { proc.interrupt() }
            var waited = 0
            while proc.isRunning && waited < 4000 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                waited += 50
            }
            if proc.isRunning { proc.terminate() }
        }
        process = nil
        if let startDate { elapsed = Date().timeIntervalSince(startDate) }
        level = 0
        peak = 0

        await convertCurrent()
        stopping = false
    }

    // MARK: - Metering

    private func meterLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if Task.isCancelled { break }
            if let startDate { elapsed = Date().timeIntervalSince(startDate) }
            if let wav = wavURL { updateLevel(from: wav) }

            if phase == .recording, !stopping, let proc = process, !proc.isRunning {
                Log.write("scrcpy exited unexpectedly")
                statusNote = "Соединение с телефоном прервалось"
                await stop()
                break
            }
        }
    }

    private func updateLevel(from wav: URL) {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: wav.path),
              let sizeNumber = attrs[.size] as? NSNumber else { return }
        let fileSize = UInt64(sizeNumber.int64Value)
        let now = Date()
        meterTicks += 1

        if readOffset > 0 && fileSize < readOffset {
            // scrcpy reopened the file after a device reconnect: restart metering
            Log.write("wav truncated (\(fileSize) < \(readOffset)), resetting meter state")
            dataOffset = 0
            readOffset = 0
            sampleWindow.removeAll(keepingCapacity: true)
            lastDataAt = nil
        }

        if dataOffset == 0 {
            guard fileSize >= 44, let handle = try? FileHandle(forReadingFrom: wav) else { return }
            let head = handle.readData(ofLength: 4096)
            try? handle.close()
            guard let layout = WavLayout.parse(head) else { return }
            dataOffset = layout.dataOffset
            readOffset = UInt64(dataOffset)
            bytesPerSecond = max(1, layout.sampleRate * layout.channels * 2)
        }

        if fileSize > readOffset {
            let available = fileSize - readOffset
            let toRead = min(available, 384_000) // cap at ~2 s per tick
            let skip = available - toRead
            if let handle = try? FileHandle(forReadingFrom: wav) {
                try? handle.seek(toOffset: readOffset + skip)
                let data = handle.readData(ofLength: Int(toRead))
                try? handle.close()
                sampleWindow.append(data)
            }
            // scrcpy/libavformat flush the WAV in buffered chunks (up to a few hundred ms),
            // so keep a rolling window of recent PCM and measure RMS over it.
            let maxBytes = Int(Double(bytesPerSecond) * windowSeconds)
            if sampleWindow.count > maxBytes {
                sampleWindow.removeFirst(sampleWindow.count - maxBytes)
            }
            readOffset = fileSize
            lastDataAt = now
            dataTicks += 1
        } else if let last = lastDataAt, now.timeIntervalSince(last) > 1.2 {
            // stream stalled for over a second: treat as silence
            sampleWindow.removeAll(keepingCapacity: true)
            lastDataAt = nil
        }

        guard !sampleWindow.isEmpty else {
            level *= 0.6
            if level < 0.001 { level = 0 }
            peak *= 0.93
            if peak < 0.001 { peak = 0 }
            return
        }

        let value = Recorder.rmsLevel(sampleWindow)
        level = level * 0.45 + value * 0.55
        peak = max(value, peak * 0.97)
    }

    /// RMS of 16-bit little-endian PCM mapped from -60..0 dBFS to 0..1.
    private static func rmsLevel(_ data: Data) -> Double {
        let samples = data.count / 2
        guard samples > 0 else { return 0 }
        var sumSquares: Double = 0
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for i in 0..<samples {
                let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))
                let value = Double(sample) / 32768.0
                sumSquares += value * value
            }
        }
        let rms = sqrt(sumSquares / Double(samples))
        guard rms > 0 else { return 0 }
        let db = 20 * log10(rms)
        return max(0, min(1, (db + 60) / 60))
    }

    // MARK: - Converting

    private func convertCurrent() async {
        guard let wav = wavURL else {
            phase = .idle
            return
        }
        Log.write("meter: ticks=\(meterTicks) dataTicks=\(dataTicks) window=\(sampleWindow.count) bytes")
        guard FileManager.default.fileExists(atPath: wav.path) else {
            wavURL = nil
            phase = .error(statusNote.isEmpty ? "Запись не началась: файл не создан" : statusNote)
            return
        }
        phase = .converting

        let baseName = wav.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "call-", with: "Call ")
        let out = recordingsDir.appendingPathComponent("\(baseName).mp3")

        guard let ffmpeg = ffmpegPath ?? Shell.find("ffmpeg") else {
            wavURL = nil
            phase = .error("ffmpeg не найден — файл остался в WAV: \(wav.lastPathComponent)")
            return
        }
        ffmpegPath = ffmpeg

        let res = await Shell.run(ffmpeg, [
            "-y", "-hide_banner", "-loglevel", "error",
            "-i", wav.path,
            "-c:a", "libmp3lame", "-b:a", "96k",
            out.path
        ], timeout: 300)

        if res.code == 0, FileManager.default.fileExists(atPath: out.path) {
            try? FileManager.default.removeItem(at: wav)
            wavURL = nil
            Log.write("saved \(out.path)")
            phase = .idle
            onSaved?()
        } else {
            let message = res.err.trimmingCharacters(in: .whitespacesAndNewlines)
            wavURL = nil
            phase = .error("Конвертация не удалась: \(message.isEmpty ? "ffmpeg exit \(res.code)" : message)")
        }
    }

    /// Remove leftover .wav files from an interrupted session.
    func cleanupWorkDir() {
        guard !isBusy else { return }
        if let files = try? FileManager.default.contentsOfDirectory(at: workDir, includingPropertiesForKeys: nil) {
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
    }

    // MARK: - Mock data for UI snapshots

    func mockRecording(elapsed: TimeInterval, level: Double) {
        phase = .recording
        self.elapsed = elapsed
        self.level = level
        self.peak = min(1, level + 0.12)
    }
}
