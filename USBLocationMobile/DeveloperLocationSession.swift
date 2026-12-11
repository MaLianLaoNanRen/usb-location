import CoreLocation
import Darwin
import Foundation
import IDevice

enum MobileLocationError: LocalizedError {
    case pairingRequired
    case invalidPairing
    case pairingStorage(Int32)
    case tunnelUnavailable
    case invalidCoordinate
    case developerService(String, Int32, Int32)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .pairingRequired:
            "请先从 Mac 导入这台 iPhone 的 RPPairing 配对文件。"
        case .invalidPairing:
            "无法读取配对记录。请选择为这台 iPhone 导出的 RPPairing 文件。"
        case .pairingStorage(let status):
            "无法访问配对记录（\(status)）。请解锁 iPhone 后重试。"
        case .tunnelUnavailable:
            "定位隧道未连接。请确认已授权 VPN 并连上 Wi‑Fi。"
        case .invalidCoordinate:
            "所选位置的经纬度无效。"
        case .developerService(let action, let code, let detail):
            "\(action)失败（\(code)/\(detail)）。请检查 Wi‑Fi、开发者模式和配对，并在 Xcode 中完成真机准备。"
        case .timedOut:
            "定位服务未及时响应。请确认 Wi‑Fi 和开发者模式已开启，然后重新连接。"
        }
    }
}

/// Owns the authenticated developer session. All native handles stay on queue.
final class DeveloperLocationSession: @unchecked Sendable {
    private let queue = DispatchQueue(label: "USBLocation.developer-location", qos: .utility)
    private var adapter: OpaquePointer?
    private var handshake: OpaquePointer?
    private var server: OpaquePointer?
    private var location: OpaquePointer?

    func set(_ coordinate: CLLocationCoordinate2D, port: UInt16, pairing: Data) async throws {
        guard CLLocationCoordinate2DIsValid(coordinate) else { throw MobileLocationError.invalidCoordinate }
        let latitude = coordinate.latitude
        let longitude = coordinate.longitude
        try await perform {
            if self.location == nil { try self.connect(port: port, pairing: pairing) }
            try Self.check(location_simulation_set(self.location, latitude, longitude), action: "发送模拟位置")
        }
    }

    func clear() async throws {
        try await perform {
            guard let location = self.location else { throw MobileLocationError.tunnelUnavailable }
            try Self.check(location_simulation_clear(location), action: "清除模拟位置")
        }
    }

    func invalidate() {
        queue.async { self.close() }
    }

    private func perform(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { continuation in
            let completion = SessionCompletion(continuation)
            let deadline = DispatchWorkItem { completion.finish(.failure(MobileLocationError.timedOut)) }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 25, execute: deadline)
            queue.async {
                guard completion.isPending else { return }
                let result = Result { try work() }
                deadline.cancel()
                let delivered = completion.finish(result)
                switch result {
                case .success where delivered:
                    break
                default:
                    self.close()
                }
            }
        }
    }

    private func connect(port: UInt16, pairing: Data) throws {
        idevice_set_global_timeout(8)
        let record = try PairingRecord.parse(pairing)
        defer { rp_pairing_file_free(record) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, SessionAddress.peer, &address.sin_addr) == 1 else {
            throw MobileLocationError.tunnelUnavailable
        }

        let connectionError = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                tunnel_create_rppairing(
                    $0, socklen_t(MemoryLayout<sockaddr_in>.size), "USB Location", record,
                    nil, nil, &adapter, &handshake
                )
            }
        }
        try Self.check(connectionError, action: "验证开发者配对")
        guard let adapter, let handshake else { throw MobileLocationError.tunnelUnavailable }
        try Self.check(remote_server_connect_rsd(adapter, handshake, &server), action: "连接 Xcode 开发者服务")
        guard let server else { throw MobileLocationError.tunnelUnavailable }
        try Self.check(location_simulation_new(server, &location), action: "开启定位模拟服务")
        guard location != nil else { throw MobileLocationError.tunnelUnavailable }
    }

    private func close() {
        // The location handle borrows the server. Release parents after their dependents.
        if let location { location_simulation_free(location) }
        if let server { remote_server_free(server) }
        if let handshake { rsd_handshake_free(handshake) }
        if let adapter { adapter_free(adapter) }
        location = nil
        server = nil
        handshake = nil
        adapter = nil
    }

    private static func check(_ error: UnsafeMutablePointer<IdeviceFfiError>?, action: String) throws {
        guard let error else { return }
        defer { idevice_error_free(error) }
        throw MobileLocationError.developerService(action, error.pointee.code, error.pointee.sub_code)
    }
}

private final class SessionCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?

    init(_ continuation: CheckedContinuation<Void, any Error>) {
        self.continuation = continuation
    }

    var isPending: Bool { lock.withLock { continuation != nil } }

    @discardableResult
    func finish(_ result: Result<Void, any Error>) -> Bool {
        let pending = lock.withLock {
            let pending = continuation
            continuation = nil
            return pending
        }
        pending?.resume(with: result)
        return pending != nil
    }
}
