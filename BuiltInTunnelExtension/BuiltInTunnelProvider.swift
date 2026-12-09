import Darwin
import Foundation
import NetworkExtension

/// LocalDevVPN-compatible packet tunnel used for StikJIT's Remote Pairing path.
/// It deliberately installs only the configured peer route; internet traffic
/// (including Apple signing and provisioning requests) stays on Wi-Fi/cellular.
final class BuiltInTunnelProvider: NEPacketTunnelProvider {
    private let defaultInterfaceAddress = "10.7.1.1/32"
    private let defaultPeerAddress = "10.7.0.1/32"

    override func startTunnel(
        options: [String: NSObject]?,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let configuration =
            (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration ?? [:]
        let interfaceCIDR = (options?["TunnelIfaceIP"] as? String)
            ?? (configuration["TunnelIfaceIP"] as? String)
            ?? defaultInterfaceAddress
        let peerCIDR = (options?["TunnelPeerIP"] as? String)
            ?? (configuration["TunnelPeerIP"] as? String)
            ?? defaultPeerAddress

        do {
            let interface = try IPv4CIDR(interfaceCIDR)
            let peer = try IPv4CIDR(peerCIDR)
            guard interface.address != peer.address else {
                throw TunnelConfigurationError.invalid("The tunnel interface and peer addresses must be different.")
            }

            let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: peer.address)
            let ipv4 = NEIPv4Settings(
                addresses: [interface.address],
                subnetMasks: [interface.subnetMask]
            )
            ipv4.includedRoutes = [
                NEIPv4Route(destinationAddress: peer.address, subnetMask: peer.subnetMask)
            ]
            ipv4.excludedRoutes = [.default()]
            settings.ipv4Settings = ipv4

            setTunnelNetworkSettings(settings) { [weak self] error in
                guard let self else {
                    completionHandler(TunnelConfigurationError.invalid("The tunnel provider stopped during startup."))
                    return
                }
                guard error == nil else {
                    completionHandler(error)
                    return
                }
                self.readNextPacketBatch()
                completionHandler(nil)
            }
        } catch {
            completionHandler(error)
        }
    }

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }

    /// Mirrors LocalDevVPN's packet behavior: swap IPv4 source/destination
    /// addresses and write the modified packets back to the virtual interface.
    /// This is the peer reflector StikJIT expects, not a general-purpose VPN.
    private func readNextPacketBatch() {
        packetFlow.readPackets { [weak self] packets, protocols in
            guard let self else { return }
            var modifiedPackets = packets

            for index in modifiedPackets.indices {
                guard index < protocols.count,
                      protocols[index].int32Value == AF_INET,
                      modifiedPackets[index].count >= 20 else { continue }
                modifiedPackets[index].withUnsafeMutableBytes { rawBuffer in
                    guard let base = rawBuffer.baseAddress,
                          rawBuffer.count >= 20 else { return }
                    let words = base.assumingMemoryBound(to: UInt32.self)
                    let source = words[3]
                    words[3] = words[4]
                    words[4] = source
                }
            }

            if !modifiedPackets.isEmpty {
                self.packetFlow.writePackets(modifiedPackets, withProtocols: protocols)
            }
            self.readNextPacketBatch()
        }
    }
}

private struct IPv4CIDR {
    let address: String
    let prefix: Int
    let subnetMask: String

    init(_ value: String) throws {
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let prefix = Int(parts[1]),
              (0...32).contains(prefix) else {
            throw TunnelConfigurationError.invalid("Invalid IPv4 CIDR value: \(value)")
        }
        let octets = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4,
              octets.allSatisfy({ UInt8($0) != nil }) else {
            throw TunnelConfigurationError.invalid("Invalid IPv4 address: \(parts[0])")
        }
        self.address = String(parts[0])
        self.prefix = prefix
        let mask: UInt32 = prefix == 0 ? 0 : (prefix == 32 ? UInt32.max : UInt32.max << (32 - prefix))
        self.subnetMask = [
            (mask >> 24) & 255,
            (mask >> 16) & 255,
            (mask >> 8) & 255,
            mask & 255
        ].map(String.init).joined(separator: ".")
    }
}

private enum TunnelConfigurationError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        if case .invalid(let message) = self { return message }
        return "Invalid tunnel configuration."
    }
}
