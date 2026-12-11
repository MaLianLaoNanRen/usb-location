import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
final class MobileLocationController {
    private(set) var hasPairing = false
    private(set) var isBusy = false
    private(set) var activeName: String?
    private(set) var message: String?
    private(set) var isError = false

    @ObservationIgnored private let tunnel = DeveloperTunnel()
    @ObservationIgnored private let locationReader = LocationReader()
    @ObservationIgnored private var session: DeveloperLocationSession?
    @ObservationIgnored private var port = SessionAddress.pairingPort
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    @ObservationIgnored private var activeCoordinate: CLLocationCoordinate2D?

    init() {
        updatePairingStatus()
        tunnel.onDisconnect = { [weak self] in
            self?.resetSession()
            self?.show("定位会话已断开。请在地图中核对当前位置。", error: true)
        }
        locationReader.onLocation = { [weak self] location in self?.verifyLocation(location) }
    }

    func updatePairingStatus() {
        do {
            hasPairing = try PairingRecord.load() != nil
        } catch {
            show(error.localizedDescription, error: true)
        }
    }

    func importPairing(_ result: Result<URL, any Error>) {
        guard !isBusy, activeName == nil else { return }
        do {
            try PairingRecord.importFile(result.get())
            hasPairing = true
            show("配对记录已导入。")
        } catch {
            show(error.localizedDescription, error: true)
        }
    }

    func removePairing() {
        guard !isBusy, activeName == nil else { return }
        do {
            try PairingRecord.remove()
            hasPairing = false
            show("配对记录已移除。")
        } catch {
            show(error.localizedDescription, error: true)
        }
    }

    func setLocation(name: String, coordinate: CLLocationCoordinate2D) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        show("正在连接定位服务…")
        do {
            guard let pairing = try PairingRecord.load() else { throw MobileLocationError.pairingRequired }
            if !tunnel.isConnected {
                resetSession()
                port = await LocalDevicePort().resolve()
                try await tunnel.start()
            }
            let link = session ?? DeveloperLocationSession()
            session = link
            try await link.set(coordinate, port: port, pairing: pairing)
            guard session === link, tunnel.isConnected else { throw MobileLocationError.tunnelUnavailable }
            activeCoordinate = coordinate
            activeName = name
            show("已发送「\(name)」。请打开地图核对当前位置。")
            locationReader.start()
            startHeartbeat()
        } catch {
            resetSession()
            show(error.localizedDescription, error: true)
        }
    }

    func restoreLocation() async {
        guard !isBusy, let session else { return }
        isBusy = true
        defer { isBusy = false }
        show("正在清除模拟位置…")
        do {
            try await session.clear()
            resetSession()
            show("已发送恢复指令。请打开地图确认实际位置。")
        } catch {
            resetSession()
            show("会话已断开。\(error.localizedDescription)", error: true)
        }
    }

    private func verifyLocation(_ location: CLLocation) {
        guard !isBusy, let activeCoordinate, let activeName,
              location.sourceInformation?.isSimulatedBySoftware == true else { return }
        let expected = CLLocation(latitude: activeCoordinate.latitude, longitude: activeCoordinate.longitude)
        if location.distance(from: expected) < 100 { show("系统已报告模拟位置「\(activeName)」。") }
    }

    private func startHeartbeat() {
        tunnel.heartbeat()
        guard heartbeat == nil else { return }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(25)) } catch { break }
                guard let self else { break }
                self.tunnel.heartbeat()
            }
        }
    }

    private func resetSession() {
        heartbeat?.cancel()
        heartbeat = nil
        locationReader.stop()
        session?.invalidate()
        session = nil
        activeName = nil
        activeCoordinate = nil
        tunnel.stop()
    }

    private func show(_ message: String, error: Bool = false) {
        self.message = message
        isError = error
    }
}

@MainActor
private final class LocationReader: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var reading = false
    var onLocation: ((CLLocation) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.showsBackgroundLocationIndicator = true
    }

    func start() {
        reading = true
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        beginUpdatesIfAuthorized()
    }

    func stop() {
        reading = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        beginUpdatesIfAuthorized()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard reading, let location = locations.last else { return }
        onLocation?(location)
    }

    private func beginUpdatesIfAuthorized() {
        guard reading, manager.authorizationStatus == .authorizedWhenInUse ||
                manager.authorizationStatus == .authorizedAlways else { return }
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
    }
}
