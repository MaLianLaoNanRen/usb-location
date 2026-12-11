import Foundation

enum SessionAddress {
    static let device = "10.7.0.0"
    static let peer = "10.7.0.1"
    static let mask = "255.255.255.255"
    static let pairingPort: UInt16 = 49152
    static let heartbeat = Data("location-session".utf8)
    static let idleTimeout: TimeInterval = 100

    static func isDeveloperPort(_ port: UInt16) -> Bool {
        // This session uses dynamically assigned TCP listeners. Exclude Lockdown.
        port >= pairingPort && port != 62078
    }
}
