import Foundation
@preconcurrency import NetworkExtension

@MainActor
final class DeveloperTunnel {
    private var connection: NETunnelProviderSession?
    private var observer: NSObjectProtocol?
    var onDisconnect: (() -> Void)?

    var isConnected: Bool { connection?.status == .connected }

    func start() async throws {
        if isConnected { return }
        stop()
        guard let bundleID = Bundle.main.bundleIdentifier else { throw MobileLocationError.tunnelUnavailable }
        let providerID = bundleID + ".tunnel"
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let existing = managers.first {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerID
        }
        let manager = existing ?? NETunnelProviderManager()

        if existing == nil || !manager.isEnabled {
            let configuration = NETunnelProviderProtocol()
            configuration.providerBundleIdentifier = providerID
            configuration.serverAddress = SessionAddress.peer
            manager.protocolConfiguration = configuration
            manager.localizedDescription = "USB 定位"
            manager.isEnabled = true
            try await manager.saveToPreferences()
        }
        try await manager.loadFromPreferences()

        guard let session = manager.connection as? NETunnelProviderSession else {
            throw MobileLocationError.tunnelUnavailable
        }
        connection = session
        do {
            if session.status != .connected && session.status != .connecting && session.status != .reasserting {
                try session.startVPNTunnel()
            }
            for _ in 0..<60 {
                switch session.status {
                case .connected:
                    observeDisconnect()
                    heartbeat()
                    return
                case .invalid:
                    throw MobileLocationError.tunnelUnavailable
                default:
                    try await Task.sleep(for: .milliseconds(200))
                }
            }
            throw MobileLocationError.tunnelUnavailable
        } catch {
            stop()
            throw error
        }
    }

    func heartbeat() {
        guard isConnected else { return }
        try? connection?.sendProviderMessage(SessionAddress.heartbeat, responseHandler: nil)
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        let session = connection
        connection = nil
        session?.stopVPNTunnel()
    }

    private func observeDisconnect() {
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let status = self.connection?.status,
                      status == .disconnected || status == .invalid else { return }
                self.onDisconnect?()
            }
        }
    }
}
