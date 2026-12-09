import Combine
import Foundation
import NetworkExtension

@MainActor
final class BuiltInTunnelManager: ObservableObject {
    static let shared = BuiltInTunnelManager()

    @Published private(set) var status: NEVPNStatus = .disconnected
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?

    private var tunnelManager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?

    private let interfaceAddress = "10.7.1.1/32"
    private let peerAddress = "10.7.0.1/32"

    private var providerBundleIdentifier: String {
        let appIdentifier = Bundle.main.bundleIdentifier ?? "com.nuclearcorez.SideStore"
        return "\(appIdentifier).BuiltInTunnelProvider"
    }

    private init() {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }
    }

    deinit {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
        }
    }

    var isConnected: Bool {
        status == .connected
    }

    var statusTitle: String {
        switch status {
        case .invalid:
            return "Not configured"
        case .disconnected:
            return "Disconnected"
        case .connecting:
            return "Connecting…"
        case .connected:
            return "Connected"
        case .reasserting:
            return "Reconnecting…"
        case .disconnecting:
            return "Disconnecting…"
        @unknown default:
            return "Unknown"
        }
    }

    var canToggle: Bool {
        !isBusy && status != .connecting && status != .disconnecting && status != .reasserting
    }

    func refresh() async {
        do {
            let managers = try await Self.loadAllManagers()
            tunnelManager = managers.first { manager in
                (manager.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerBundleIdentifier
            }
            status = tunnelManager?.connection.status ?? .disconnected
        } catch {
            errorMessage = "Couldn't read tunnel status: \(error.localizedDescription)"
        }
    }

    func toggleConnection() async {
        if status == .connected {
            await disconnect()
        } else {
            await connect()
        }
    }

    func connect() async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            let manager = try await configuredManager()
            tunnelManager = manager

            if manager.connection.status == .connected {
                status = .connected
                return
            }

            try await Self.save(manager)
            try await Self.reload(manager)
            try manager.connection.startVPNTunnel()
            status = .connecting
        } catch {
            errorMessage = Self.friendlyMessage(for: error)
            await refresh()
        }
    }

    func disconnect() async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            let manager = try await configuredManager()
            tunnelManager = manager
            manager.connection.stopVPNTunnel()
            status = .disconnecting
        } catch {
            errorMessage = "Couldn't disconnect: \(error.localizedDescription)"
            await refresh()
        }
    }

    private func configuredManager() async throws -> NETunnelProviderManager {
        let managers = try await Self.loadAllManagers()
        let manager = managers.first { candidate in
            (candidate.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerBundleIdentifier
        } ?? NETunnelProviderManager()

        let tunnelProtocol = (manager.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
        tunnelProtocol.providerBundleIdentifier = providerBundleIdentifier
        tunnelProtocol.serverAddress = "LocalStore local device tunnel"
        tunnelProtocol.providerConfiguration = [
            "TunnelInterfaceAddress": interfaceAddress,
            "TunnelPeerAddress": peerAddress
        ]

        manager.protocolConfiguration = tunnelProtocol
        manager.localizedDescription = "LocalStore Built-In Tunnel"
        manager.isEnabled = true
        manager.isOnDemandEnabled = false
        return manager
    }

    private static func loadAllManagers() async throws -> [NETunnelProviderManager] {
        try await withCheckedThrowingContinuation { continuation in
            NETunnelProviderManager.loadAllFromPreferences { managers, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: managers ?? [])
                }
            }
        }
    }

    private static func save(_ manager: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { continuation in
            manager.saveToPreferences { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private static func reload(_ manager: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { continuation in
            manager.loadFromPreferences { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private static func friendlyMessage(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NEVPNErrorDomain {
            return "iOS couldn't start the built-in tunnel (\(nsError.localizedDescription)). Check that this app's signing profile permits the Network Extension entitlement."
        }
        return "Couldn't connect: \(error.localizedDescription)"
    }
}
