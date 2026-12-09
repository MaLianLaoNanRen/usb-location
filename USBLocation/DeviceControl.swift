import Foundation

nonisolated struct USBPhone: Identifiable, Sendable {
    let id: String
    let name: String
    let version: String?
    let developerMode: String?

    init?(_ record: [String: Any]) {
        let properties = record["properties"] as? [String: Any] ?? [:]
        let hardware = properties["hardware"] as? [String: Any] ?? [:]
        let connection = properties["connection"] as? [String: Any] ?? [:]
        let state = properties["state"] as? [String: Any] ?? [:]
        let identity = properties["identity"] as? [String: Any] ?? [:]
        let legacyHardware = record["hardwareProperties"] as? [String: Any] ?? [:]
        let legacyConnection = record["connectionProperties"] as? [String: Any] ?? [:]
        let legacyDevice = record["deviceProperties"] as? [String: Any] ?? [:]

        let type = (hardware["deviceType"] ?? legacyHardware["deviceType"]) as? String
        let product = (hardware["productType"] ?? legacyHardware["productType"]) as? String
        guard type == "iPhone" || product?.hasPrefix("iPhone") == true else { return nil }

        let transport = (connection["transportType"] ?? legacyConnection["transportType"]) as? String
        let tunnelState = (connection["tunnelState"] ?? legacyConnection["tunnelState"]) as? String
        guard transport?.lowercased() == "wired", tunnelState != "unavailable",
              let id = record["identifier"] as? String, !id.isEmpty
        else { return nil }

        self.id = id
        name = (legacyDevice["name"] ?? identity["name"]) as? String ?? "iPhone"
        version = (legacyDevice["osVersionNumber"] ?? state["osVersionNumber"]) as? String
        developerMode = (legacyDevice["developerModeStatus"] ?? state["developerModeStatus"]) as? String
    }

    var label: String {
        if let version { "\(name) · iOS \(version)" } else { name }
    }
}

nonisolated enum DeviceError: LocalizedError {
    case invalidDeviceList
    case noPhone
    case disconnected
    case choosePhone
    case developerModeOff
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidDeviceList: "无法读取 devicectl 返回的设备列表。"
        case .noPhone: "未找到 USB 连接的 iPhone。请插入数据线、解锁 iPhone 并信任这台 Mac。"
        case .disconnected: "选中的 iPhone 已断开。请重新连接或选择一台设备。"
        case .choosePhone: "检测到多台 iPhone。请先选择要设置的设备。"
        case .developerModeOff: "请在 iPhone 的「设置 → 隐私与安全性」中启用开发者模式。"
        case .commandFailed(let detail): detail
        }
    }
}

nonisolated enum DeviceControl {
    @concurrent
    static func phones() async throws -> [USBPhone] {
        let data = try run(["list", "devices", "--json-output", "-"])
        guard let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = document["result"] as? [String: Any],
              let devices = result["devices"] as? [[String: Any]]
        else { throw DeviceError.invalidDeviceList }

        return devices.compactMap(USBPhone.init)
    }

    @concurrent
    static func set(_ phone: USBPhone, latitude: Double, longitude: Double) async throws {
        try run([
            "device", "simulate", "location", "coordinate", "--device", phone.id,
            "--latitude=\(latitude)", "--longitude=\(longitude)"
        ])
    }

    @concurrent
    static func clear(_ phone: USBPhone) async throws {
        try run(["device", "simulate", "location", "clear", "--device", phone.id])
    }

    @discardableResult
    private static func run(_ arguments: [String]) throws -> Data {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["devicectl"] + arguments + ["--quiet", "--timeout", "15"]
        process.standardOutput = output
        process.standardError = output
        try process.run()

        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let detail = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let message = detail.isEmpty
                ? "devicectl 未完成操作（退出码 \(process.terminationStatus)）。"
                : String(detail.prefix(1_000))
            throw DeviceError.commandFailed(message)
        }
        return data
    }
}
