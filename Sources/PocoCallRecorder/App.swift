import SwiftUI
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.post(name: .appWillTerminate, object: nil)
    }
}

extension Notification.Name {
    static let appWillTerminate = Notification.Name("PocoCallRecorder.appWillTerminate")
}

struct PocoCallRecorderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var phone = PhoneMonitor()
    @State private var recorder = Recorder.shared
    @State private var recordings = RecordingsStore()

    var body: some Scene {
        WindowGroup("Call Recorder") {
            ContentView(phone: phone, recorder: recorder, recordings: recordings)
                .onAppear {
                    recorder.onSaved = { [recordings] in recordings.reload() }
                    recorder.cleanupWorkDir()
                    recordings.reload()
                    phone.start()
                }
                .onReceive(NotificationCenter.default.publisher(for: .appWillTerminate)) { _ in
                    Task { await recorder.stop() }
                }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
