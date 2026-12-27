import SwiftUI
import AppKit

struct ContentView: View {
    let phone: PhoneMonitor
    let recorder: Recorder
    let recordings: RecordingsStore
    /// ImageRenderer does not draw ScrollView content, so snapshots use a plain stack.
    var staticContent: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Call Recorder")
                    .font(.title2.weight(.semibold))
                Text("Запись звонков с телефона по USB")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            phoneCard
            recordCard
            recordingsCard
        }
        .padding(18)
        .frame(minWidth: 540, idealWidth: 560, minHeight: 680)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Phone

    private var phoneCard: some View {
        Card(title: "Телефон") {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 11, height: 11)
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 3) {
                    if let info = phone.phone {
                        Text(info.model)
                            .font(.headline)
                        Text(phoneDetails(info))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(phoneHeadline)
                            .font(.headline)
                        Text(phoneSubline)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let info = phone.phone, let battery = info.battery {
                    Label("\(battery)%", systemImage: batteryIcon(battery))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var phoneHeadline: String {
        if phone.adbMissing { return "adb не найден" }
        return phone.problem.isEmpty ? "Телефон не подключён" : phone.problem
    }

    private var phoneSubline: String {
        if phone.adbMissing { return "Установите: brew install android-platform-tools" }
        return "Подключите POCO по USB и включите отладку по USB"
    }

    private var statusColor: Color {
        if phone.isConnected { return .green }
        if phone.adbMissing { return .red }
        return Color(nsColor: .tertiaryLabelColor)
    }

    private func phoneDetails(_ info: PhoneInfo) -> String {
        var parts: [String] = []
        if !info.android.isEmpty { parts.append("Android \(info.android)") }
        if !info.osName.isEmpty { parts.append("HyperOS \(info.osName)") }
        parts.append(info.serial)
        return parts.joined(separator: " · ")
    }

    private func batteryIcon(_ level: Int) -> String {
        if level >= 87 { return "battery.100" }
        if level >= 62 { return "battery.75" }
        if level >= 37 { return "battery.50" }
        if level >= 12 { return "battery.25" }
        return "battery.0"
    }

    // MARK: - Recording

    private var recordCard: some View {
        Card(title: "Запись") {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(timeString(recorder.elapsed))
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .contentTransition(.numericText())
                    Text(phaseText)
                        .font(.callout)
                        .foregroundStyle(recorder.phase.isError ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary))
                        .lineLimit(2)
                }
                Spacer()
                Button {
                    Task {
                        if recorder.isRecording {
                            await recorder.stop()
                        } else {
                            await recorder.start()
                        }
                    }
                } label: {
                    Label(recorder.isRecording ? "Остановить" : "Начать запись",
                          systemImage: recorder.isRecording ? "stop.fill" : "record.circle")
                        .frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
                .tint(recorder.isRecording ? .red : .accentColor)
                .controlSize(.large)
                .disabled(!canRecordNow)
            }

            LevelMeterView(level: recorder.level, peak: recorder.peak)

            if let hint = hintText {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var canRecordNow: Bool {
        recorder.isRecording || (recorder.phase == .idle && phone.isConnected && recorder.missingTool == nil)
    }

    private var phaseText: String {
        switch recorder.phase {
        case .idle:
            if recorder.missingTool != nil { return "Не хватает инструмента" }
            return "Готово к записи"
        case .recording:
            return "Идёт запись (VOICE_CALL, без громкой связи)"
        case .converting:
            return "Сохранение в MP3…"
        case .error(let message):
            return message
        }
    }

    private var hintText: String? {
        if recorder.phase == .recording {
            if recorder.elapsed > 2 && recorder.peak < 0.02 {
                return "Звук появится, когда на телефоне идёт разговор: VOICE_CALL отдаёт аудио только во время звонка."
            }
            return nil
        }
        if recorder.phase == .converting { return nil }
        if let tool = recorder.missingTool {
            return "Не установлен \(tool). Выполните: brew install \(tool)"
        }
        if recorder.phase.isError { return nil }
        if !phone.isConnected {
            return "Подключите телефон по USB с включённой отладкой по USB, затем нажмите «Начать запись»."
        }
        return "Нажмите «Начать запись» и позвоните или примите звонок."
    }

    // MARK: - Recordings

    private var recordingsCard: some View {
        Card(title: "Записи") {
            if recordings.items.isEmpty {
                Text("Пока нет записей")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else if staticContent {
                VStack(spacing: 6) {
                    ForEach(recordings.items) { item in
                        recordingRow(item)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(recordings.items) { item in
                            recordingRow(item)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }

            HStack(spacing: 10) {
                Text("\(recordings.items.count) шт · \(recorder.recordingsDir.path)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Обновить") { recordings.reload() }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                Button("Открыть папку") {
                    NSWorkspace.shared.open(recorder.recordingsDir)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(Color.accentColor)
            }
        }
    }

    private func recordingRow(_ item: RecordingItem) -> some View {
        let isPlaying = recordings.playingID == item.id
        return HStack(spacing: 10) {
            Button {
                recordings.toggle(item)
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.callout.weight(.medium))
                Text("\(timeString(item.duration)) · \(sizeString(item.sizeBytes))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "folder")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Показать в Finder")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isPlaying ? Color.accentColor.opacity(0.12) : Color.clear)
        )
    }

    // MARK: - Formatting

    private func timeString(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func sizeString(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

extension Recorder.Phase {
    var isError: Bool {
        if case .error = self { return true }
        return false
    }
}

struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        )
    }
}

struct LevelMeterView: View {
    let level: Double
    let peak: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .green, location: 0.0),
                                    .init(color: .yellow, location: 0.65),
                                    .init(color: .red, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, level)))))
                        .animation(.linear(duration: 0.08), value: level)
                    Rectangle()
                        .fill(Color.primary.opacity(0.55))
                        .frame(width: 2, height: 14)
                        .offset(x: max(0, min(geo.size.width - 2, geo.size.width * CGFloat(min(1, max(0, peak))) - 1)))
                        .animation(.linear(duration: 0.08), value: peak)
                }
            }
            .frame(height: 14)

            HStack {
                Text("Уровень")
                Spacer()
                Text(dBText)
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var dBText: String {
        if level <= 0.001 { return "−∞ дБ" }
        let db = level * 60 - 60
        return String(format: "%.0f дБ", db)
    }
}
