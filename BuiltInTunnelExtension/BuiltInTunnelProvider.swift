import Darwin
import Foundation
import NetworkExtension

/// Local-only packet reflector used by LocalStore for StikJIT device traffic.
/// It does not connect to a remote VPN server or install a default internet route.
final class BuiltInTunnelProvider: NEPacketTunnelProvider {
    private let interfaceAddress = "10.7.1.1"
    private let peerAddress = "10.7.0.1"
    private let subnetMask = "255.255.255.255"

    override func startTunnel(
        options: [String: NSObject]?,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: peerAddress)
        let ipv4 = NEIPv4Settings(
            addresses: [interfaceAddress],
            subnetMasks: [subnetMask]
        )

        // Only route the local RSD peer address through this provider.
        // All other IPv4 traffic, including internet and Apple signing traffic,
        // remains on the device's normal Wi-Fi or cellular connection.
        ipv4.includedRoutes = [
            NEIPv4Route(destinationAddress: peerAddress, subnetMask: subnetMask)
        ]
        ipv4.excludedRoutes = [.default()]
        settings.ipv4Settings = ipv4

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else {
                completionHandler(NSError(
                    domain: "LocalStore.BuiltInTunnel",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Tunnel provider was released during startup."]
                ))
                return
            }

            guard error == nil else {
                completionHandler(error)
                return
            }

            self.readNextPacketBatch()
            completionHandler(nil)
        }
    }

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }

    private func readNextPacketBatch() {
        packetFlow.readPackets { [weak self] packets, protocols in
            guard let self else { return }

            var reflectedPackets: [Data] = []
            reflectedPackets.reserveCapacity(packets.count)

            for (index, packet) in packets.enumerated() {
                guard index < protocols.count,
                      protocols[index].int32Value == AF_INET,
                      let reflected = Self.reflectIPv4Packet(packet) else {
                    continue
                }
                reflectedPackets.append(reflected)
            }

            if !reflectedPackets.isEmpty {
                let ipv4Protocol = NSNumber(value: AF_INET)
                _ = self.packetFlow.writePackets(
                    reflectedPackets,
                    withProtocols: Array(repeating: ipv4Protocol, count: reflectedPackets.count)
                )
            }

            self.readNextPacketBatch()
        }
    }

    /// Reflects a local IPv4 packet by swapping its source and destination.
    /// Swapping the address words preserves the IPv4 and transport pseudo-header
    /// checksums, so the packet can be delivered back to the originating socket.
    private static func reflectIPv4Packet(_ packet: Data) -> Data? {
        guard packet.count >= 20 else { return nil }

        var bytes = [UInt8](packet)
        guard bytes[0] >> 4 == 4 else { return nil }

        let headerLength = Int(bytes[0] & 0x0F) * 4
        guard headerLength >= 20, bytes.count >= headerLength else { return nil }

        for offset in 0..<4 {
            bytes.swapAt(12 + offset, 16 + offset)
        }

        return Data(bytes)
    }
}
