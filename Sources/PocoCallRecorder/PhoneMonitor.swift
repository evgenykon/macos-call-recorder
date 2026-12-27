import Foundation
import Observation

struct PhoneInfo: Equatable {
    var serial: String
    var model: String
    var android: String
    var osName: String
    var battery: Int?
}

/// Polls `adb devices` to know whether the phone is connected and ready.
@MainActor
@Observable
final class PhoneMonitor {
    var phone: PhoneInfo?
    var problem: String = "Проверка…"
    var adbPath: String? = Shell.find("adb")
    var isRefreshing = false

    private var task: Task<Void, Never>?

    var isConnected: Bool { phone != nil }
    var adbMissing: Bool { adbPath == nil }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        guard let adb = adbPath ?? Shell.find("adb") else {
            adbPath = nil
            phone = nil
            problem = "adb не найден (brew install android-platform-tools)"
            return
        }
        adbPath = adb

        let devices = await Shell.run(adb, ["devices", "-l"], timeout: 6)
        guard devices.code == 0 else {
            phone = nil
            problem = "adb: \(firstLine(devices.err))"
            return
        }

        var serial: String?
        var state: String?
        for line in devices.out.split(separator: "\n").dropFirst() {
            let tokens = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard tokens.count >= 2 else { continue }
            serial = tokens[0]
            state = tokens[1]
            break
        }

        guard let serial, let state else {
            phone = nil
            problem = "Телефон не подключён"
            return
        }

        switch state {
        case "device":
            break
        case "unauthorized":
            phone = nil
            problem = "Подтвердите отладку по USB на телефоне"
            return
        case "offline":
            phone = nil
            problem = "Устройство offline — переткните кабель"
            return
        default:
            phone = nil
            problem = "Состояние: \(state)"
            return
        }

        let props = await Shell.run(adb, [
            "-s", serial, "shell",
            "getprop ro.product.model; getprop ro.build.version.release; getprop ro.mi.os.version.name; dumpsys battery | grep -m1 ' level:'"
        ], timeout: 6)
        let lines = props.out.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }

        let model = lines.count > 0 ? lines[0] : ""
        let android = lines.count > 1 ? lines[1] : ""
        let osName = lines.count > 2 ? lines[2] : ""
        var battery: Int?
        if let batteryLine = lines.first(where: { $0.hasPrefix("level:") }) {
            battery = Int(batteryLine.dropFirst("level:".count).trimmingCharacters(in: .whitespaces))
        }

        let info = PhoneInfo(
            serial: serial,
            model: model.isEmpty ? "Android" : model,
            android: android,
            osName: osName,
            battery: battery
        )
        if phone != info {
            Log.write("phone connected: \(info.model) android=\(info.android) os=\(info.osName) serial=\(info.serial)")
        }
        phone = info
        problem = ""
    }

    private func firstLine(_ text: String) -> String {
        text.split(separator: "\n").first.map(String.init) ?? text
    }

    // MARK: - Mock data for UI snapshots

    static func mockConnected() -> PhoneMonitor {
        let monitor = PhoneMonitor()
        monitor.phone = PhoneInfo(serial: "A1B2C3D4E5F6", model: "POCO X4 Pro 5G", android: "13", osName: "OS1.0", battery: 76)
        monitor.problem = ""
        return monitor
    }

    static func mockDisconnected() -> PhoneMonitor {
        let monitor = PhoneMonitor()
        monitor.phone = nil
        monitor.problem = "Телефон не подключён"
        return monitor
    }
}
