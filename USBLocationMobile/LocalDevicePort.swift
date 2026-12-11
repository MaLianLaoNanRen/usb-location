// Local Bonjour resolution is based on LocSim (MIT). See THIRD_PARTY_NOTICES.md.
import Darwin
import Foundation

@MainActor
final class LocalDevicePort: NSObject, @preconcurrency NetServiceBrowserDelegate, @preconcurrency NetServiceDelegate {
    private var browser: NetServiceBrowser?
    private var services: [NetService] = []
    private var result: CheckedContinuation<UInt16, Never>?

    func resolve() async -> UInt16 {
        await withCheckedContinuation { continuation in
            result = continuation
            let browser = NetServiceBrowser()
            browser.delegate = self
            self.browser = browser
            browser.searchForServices(ofType: "_remotepairing._tcp.", inDomain: "local.")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self.finish(SessionAddress.pairingPort)
            }
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        finish(SessionAddress.pairingPort)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        guard result != nil else { return }
        services.append(service)
        service.delegate = self
        service.resolve(withTimeout: 2)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        guard let port = UInt16(exactly: sender.port), SessionAddress.isDeveloperPort(port) else { return }
        let local = Self.interfaceAddresses()
        let advertised = (sender.addresses ?? []).compactMap { address in
            address.withUnsafeBytes { bytes -> String? in
                guard bytes.count >= MemoryLayout<sockaddr>.size,
                      let pointer = bytes.baseAddress else { return nil }
                return Self.host(pointer.assumingMemoryBound(to: sockaddr.self), length: socklen_t(bytes.count))
            }
        }
        if advertised.contains(where: local.contains) { finish(port) }
    }

    private func finish(_ port: UInt16) {
        guard let result else { return }
        self.result = nil
        browser?.stop()
        browser = nil
        services.forEach { $0.stop() }
        services.removeAll()
        result.resume(returning: port)
    }

    private static func interfaceAddresses() -> Set<String> {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return [] }
        defer { freeifaddrs(head) }

        var addresses: Set<String> = []
        var cursor = head
        while let interface = cursor {
            defer { cursor = interface.pointee.ifa_next }
            guard let address = interface.pointee.ifa_addr,
                  address.pointee.sa_family == AF_INET || address.pointee.sa_family == AF_INET6,
                  let host = host(address, length: socklen_t(address.pointee.sa_len)) else { continue }
            addresses.insert(host)
        }
        return addresses
    }

    private static func host(_ address: UnsafePointer<sockaddr>, length: socklen_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(address, length, &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else {
            return nil
        }
        let bytes = buffer.prefix(while: { $0 != 0 && $0 != 37 }).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self).lowercased()
    }
}
