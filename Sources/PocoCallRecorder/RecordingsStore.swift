import Foundation
import AVFoundation
import Observation

struct RecordingItem: Identifiable, Equatable {
    let id: String
    let url: URL
    let title: String
    let date: Date
    let duration: TimeInterval
    let sizeBytes: Int64
}

/// Lists recorded MP3 files and plays them back.
@MainActor
@Observable
final class RecordingsStore {
    var items: [RecordingItem] = []
    var playingID: String?
    var playbackError: String?

    let dir: URL

    private var player: AVAudioPlayer?
    private var watchTask: Task<Void, Never>?

    init(dir: URL? = nil) {
        self.dir = dir ?? Recorder.shared.recordingsDir
    }

    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey])) ?? []
        var loaded: [RecordingItem] = []
        for url in urls where url.pathExtension.lowercased() == "mp3" {
            let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey])
            let date = values?.creationDate ?? values?.contentModificationDate ?? Date.distantPast
            let size = Int64(values?.fileSize ?? 0)
            let duration = (try? AVAudioPlayer(contentsOf: url))?.duration ?? 0
            loaded.append(RecordingItem(
                id: url.path,
                url: url,
                title: makeTitle(from: url, date: date),
                date: date,
                duration: duration,
                sizeBytes: size
            ))
        }
        items = loaded.sorted { $0.date > $1.date }
    }

    private func makeTitle(from url: URL, date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMM, HH:mm"
        return formatter.string(from: date)
    }

    func toggle(_ item: RecordingItem) {
        if playingID == item.id {
            stopPlayback()
            return
        }
        stopPlayback()
        playbackError = nil
        do {
            let player = try AVAudioPlayer(contentsOf: item.url)
            player.prepareToPlay()
            player.play()
            self.player = player
            playingID = item.id
            watchTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard let self else { break }
                    if self.player?.isPlaying != true {
                        self.stopPlayback()
                        break
                    }
                }
            }
        } catch {
            playbackError = error.localizedDescription
        }
    }

    func stopPlayback() {
        watchTask?.cancel()
        watchTask = nil
        player?.stop()
        player = nil
        playingID = nil
    }

    // MARK: - Mock data for UI snapshots

    static func mock() -> RecordingsStore {
        let store = RecordingsStore(dir: URL(fileURLWithPath: "/private/tmp/nonexistent-poco-dir"))
        store.items = [
            RecordingItem(id: "1", url: URL(fileURLWithPath: "/tmp/a.mp3"), title: "26 дек., 18:42", date: Date(), duration: 507, sizeBytes: 6_200_000),
            RecordingItem(id: "2", url: URL(fileURLWithPath: "/tmp/b.mp3"), title: "26 дек., 12:07", date: Date().addingTimeInterval(-3600 * 6), duration: 73, sizeBytes: 900_000),
            RecordingItem(id: "3", url: URL(fileURLWithPath: "/tmp/c.mp3"), title: "25 дек., 21:15", date: Date().addingTimeInterval(-86400), duration: 1322, sizeBytes: 16_000_000)
        ]
        store.playingID = "1"
        return store
    }
}
