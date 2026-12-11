// The address swap is based on LocSim (MIT). See THIRD_PARTY_NOTICES.md.
import Foundation

enum DeveloperPacket {
    private static let localAddress = Data([10, 7, 0, 0])
    private static let peerAddress = Data([10, 7, 0, 1])

    static func localReply(to packet: Data) -> Data? {
        let start = packet.startIndex
        guard packet.count >= 40, packet[start] >> 4 == 4, packet[start + 9] == 6 else { return nil }
        let headerSize = Int(packet[start] & 0x0f) * 4
        let totalSize = Int(word(in: packet, at: start + 2))
        let fragment = word(in: packet, at: start + 6)
        guard headerSize >= 20, totalSize >= headerSize + 20, totalSize <= packet.count,
              fragment & 0x3fff == 0 else { return nil }
        let source = start + 12 ..< start + 16
        let destination = start + 16 ..< start + 20
        guard packet[source] == localAddress, packet[destination] == peerAddress else { return nil }

        let sourcePort = word(in: packet, at: start + headerSize)
        let destinationPort = word(in: packet, at: start + headerSize + 2)
        guard SessionAddress.isDeveloperPort(sourcePort),
              SessionAddress.isDeveloperPort(destinationPort) else { return nil }

        // Swapping both addresses preserves the IPv4 and TCP checksums.
        var reply = packet
        reply.replaceSubrange(source, with: peerAddress)
        reply.replaceSubrange(destination, with: localAddress)
        return reply
    }

    private static func word(in packet: Data, at offset: Int) -> UInt16 {
        UInt16(packet[offset]) << 8 | UInt16(packet[offset + 1])
    }
}
