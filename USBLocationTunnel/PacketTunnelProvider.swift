// The local route and address swap are based on LocSim (MIT). See THIRD_PARTY_NOTICES.md.
import Foundation
@preconcurrency import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider, @unchecked Sendable {
    private let queue = DispatchQueue(label: "USBLocation.tunnel")
    private var watchdog: DispatchSourceTimer?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: SessionAddress.device)
        let ipv4 = NEIPv4Settings(addresses: [SessionAddress.device], subnetMasks: [SessionAddress.mask])
        ipv4.includedRoutes = [
            NEIPv4Route(destinationAddress: SessionAddress.peer, subnetMask: SessionAddress.mask)
        ]
        ipv4.excludedRoutes = [.default()]
        settings.ipv4Settings = ipv4

        setTunnelNetworkSettings(settings) { error in
            if let error {
                completionHandler(error)
                return
            }
            self.startWatchdog()
            self.readPackets()
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        queue.async {
            self.watchdog?.cancel()
            self.watchdog = nil
            completionHandler()
        }
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        if messageData == SessionAddress.heartbeat {
            queue.async {
                self.watchdog?.schedule(deadline: .now() + SessionAddress.idleTimeout)
            }
        }
        completionHandler?(nil)
    }

    private func startWatchdog() {
        queue.async {
            self.watchdog?.cancel()
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + SessionAddress.idleTimeout)
            timer.setEventHandler { [weak self] in self?.cancelTunnelWithError(nil) }
            self.watchdog = timer
            timer.resume()
        }
    }

    private func readPackets() {
        packetFlow.readPackets { [weak self] packets, families in
            guard let self else { return }
            let localPackets = zip(packets, families).compactMap { packet, family in
                family.int32Value == AF_INET ? DeveloperPacket.localReply(to: packet) : nil
            }
            if !localPackets.isEmpty {
                let protocols = Array(repeating: NSNumber(value: AF_INET), count: localPackets.count)
                packetFlow.writePackets(localPackets, withProtocols: protocols)
            }
            readPackets()
        }
    }
}
