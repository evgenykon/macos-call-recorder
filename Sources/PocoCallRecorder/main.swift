import Foundation

let arguments = CommandLine.arguments

if let index = arguments.firstIndex(of: "--selftest") {
    let seconds = index + 1 < arguments.count ? (Double(arguments[index + 1]) ?? 5) : 5
    Task { @MainActor in
        let recorder = Recorder.shared
        recorder.cleanupWorkDir()
        await recorder.start()
        print("start phase=\(recorder.phase)")
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        print(String(format: "elapsed=%.1f level=%.3f peak=%.3f", recorder.elapsed, recorder.level, recorder.peak))
        await recorder.stop()
        print("stop phase=\(recorder.phase)")
        let store = RecordingsStore()
        store.reload()
        print("items=\(store.items.count)")
        for item in store.items.prefix(3) {
            print(" - \(item.title) | \(Int(item.duration))s | \(item.sizeBytes) bytes")
        }
        exit(0)
    }
    RunLoop.main.run()
} else if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
    let variant = index + 2 < arguments.count ? arguments[index + 2] : "recording"
    let path = arguments[index + 1]
    MainActor.assumeIsolated {
        SnapshotRunner.run(to: path, variant: variant)
    }
} else {
    PocoCallRecorderApp.main()
}
