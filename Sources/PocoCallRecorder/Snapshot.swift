import SwiftUI
import AppKit

/// Renders the main window UI off-screen into a PNG so the layout can be checked
/// without taking a screenshot of the display.
@MainActor
enum SnapshotRunner {
    static func run(to path: String, variant: String = "recording") {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let phone: PhoneMonitor
        let recorder = Recorder.shared
        let recordings = RecordingsStore.mock()

        switch variant {
        case "idle":
            phone = PhoneMonitor.mockConnected()
            recorder.phase = .idle
            recorder.elapsed = 0
            recorder.level = 0
            recorder.peak = 0
        case "disconnected":
            phone = PhoneMonitor.mockDisconnected()
            recorder.phase = .idle
            recorder.elapsed = 0
            recorder.level = 0
            recorder.peak = 0
        default:
            phone = PhoneMonitor.mockConnected()
            recorder.mockRecording(elapsed: 142, level: 0.55)
        }

        let view = ContentView(phone: phone, recorder: recorder, recordings: recordings, staticContent: true)
            .frame(width: 580, height: 720)
            .background(Color(nsColor: .windowBackgroundColor))

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2

        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("snapshot: render failed\n".utf8))
            exit(1)
        }

        do {
            try png.write(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("snapshot: write failed: \(error)\n".utf8))
            exit(1)
        }
        print("snapshot written: \(path)")
        exit(0)
    }
}
