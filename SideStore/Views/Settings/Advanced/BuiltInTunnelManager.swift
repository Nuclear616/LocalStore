import Combine
import Foundation
import NetworkExtension
import Minimuxer
import UIKit

enum LocalStoreTunnelBackend: String, CaseIterable, Identifiable {
    case builtIn
    case localDevVPN

    var id: String { rawValue }

    var title: String {
        switch self {
        case .builtIn: return "Built-In"
        case .localDevVPN: return "LocalDevVPN"
        }
    }

    var providerBundleIdentifier: String {
        switch self {
        case .builtIn:
            let appIdentifier = Bundle.main.bundleIdentifier ?? "com.nuclearcorez.SideStore"
            return "\(appIdentifier).BuiltInTunnelProvider"
        case .localDevVPN:
            return "com.jkcoxson.LocalDevVPN.TunnelProv"
        }
    }
}

@MainActor
final class BuiltInTunnelManager: ObservableObject {
    static let shared = BuiltInTunnelManager()

    @Published private(set) var status: NEVPNStatus = .disconnected
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?
    @Published private(set) var localDevVPNFeedback: String?
    @Published private(set) var backend: LocalStoreTunnelBackend =
        LocalStoreTunnelBackend(rawValue: UserDefaults.standard.string(forKey: "LocalStore.TunnelBackend") ?? "") ?? .builtIn

    private var tunnelManager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?
    private var localDevVPNRequestToken: UUID?
    private var pendingLocalDevVPNCommand: LocalDevVPNCommand?
    private var isEMProxyRunning = false

    private let interfaceKey = "LocalStore.TunnelIfaceIP"
    private let peerKey = "LocalStore.TunnelPeerIP"
    private let localDevVPNCallbackScheme = "localstore-vpn"

    @Published private(set) var interfaceAddress: String =
        UserDefaults.standard.string(forKey: "LocalStore.TunnelIfaceIP") ?? "10.7.1.1/32"
    @Published private(set) var peerAddress: String =
        UserDefaults.standard.string(forKey: "LocalStore.TunnelPeerIP") ?? "10.7.0.1/32"

    private enum LocalDevVPNCommand {
        case enable
        case disable
    }

    func updateConnectionConfiguration(interfaceAddress: String, peerAddress: String) {
        let interface = interfaceAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let peer = peerAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidIPv4CIDR(interface), Self.isValidIPv4CIDR(peer) else {
            errorMessage = "Enter valid IPv4 CIDR values, such as 10.7.1.1/32 and 10.7.0.1/32."
            return
        }
        guard interface.split(separator: "/").first != peer.split(separator: "/").first else {
            errorMessage = "The tunnel interface and device peer must use different IP addresses."
            return
        }
        self.interfaceAddress = interface
        self.peerAddress = peer
        UserDefaults.standard.set(interface, forKey: interfaceKey)
        UserDefaults.standard.set(peer, forKey: peerKey)
        errorMessage = nil
    }

    private static func isValidIPv4CIDR(_ value: String) -> Bool {
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let prefix = Int(parts[1]), (0...32).contains(prefix) else { return false }
        let octets = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        return octets.count == 4 && octets.allSatisfy { UInt8($0) != nil }
    }

    private init() {
        LocalHTTPConnectProxy.shared.onStateChange = { [weak self] running, error in
            Task { @MainActor [weak self] in
                guard let self, self.backend == .builtIn else { return }
                self.status = running ? .connected : .disconnected
                if let error {
                    self.errorMessage = "Built-in proxy couldn't start: " + error.localizedDescription
                }
            }
        }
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

    var isConnected: Bool { status == .connected }

    var statusTitle: String {
        if backend == .localDevVPN, let localDevVPNFeedback {
            return localDevVPNFeedback
        }
        switch status {
        case .invalid: return "Not configured"
        case .disconnected: return backend == .localDevVPN ? "Not connected (external app)" : "Disconnected"
        case .connecting: return "Connecting…"
        case .connected: return "Connected"
        case .reasserting: return "Reconnecting…"
        case .disconnecting: return "Disconnecting…"
        @unknown default: return "Unknown"
        }
    }

    var canToggle: Bool {
        !isBusy && status != .connecting && status != .disconnecting && status != .reasserting
    }

    func selectBackend(_ newBackend: LocalStoreTunnelBackend) async {
        guard backend != newBackend else { return }
        guard !isBusy && status != .connected && status != .connecting && status != .reasserting && status != .disconnecting else {
            errorMessage = "Wait for the current connection action to finish before switching providers."
            return
        }
        backend = newBackend
        UserDefaults.standard.set(newBackend.rawValue, forKey: "LocalStore.TunnelBackend")
        errorMessage = nil
        localDevVPNFeedback = nil
        await refresh()
    }

    func refresh() async {
        if backend == .builtIn {
            tunnelManager = nil
            status = LocalHTTPConnectProxy.shared.isRunning ? .connected : .disconnected
            return
        }
        if backend == .localDevVPN {
            // iOS does not expose another app's private VPN state to LocalStore.
            tunnelManager = nil
            if localDevVPNRequestToken == nil { status = .disconnected }
            return
        }
        do {
            let managers = try await Self.loadAllManagers()
            tunnelManager = managers.first { manager in
                (manager.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == backend.providerBundleIdentifier
            }
            status = tunnelManager?.connection.status ?? .disconnected
        } catch {
            errorMessage = "Couldn't read tunnel status: \(error.localizedDescription)"
        }
    }

    func toggleConnection() async {
        if backend == .localDevVPN {
            await connect()
        } else if status == .connected {
            await disconnect()
        } else {
            await connect()
        }
    }

    func connect() async {
        guard !isBusy else { return }
        if backend == .localDevVPN {
            requestLocalDevVPN(command: .enable)
            return
        }
        if backend == .builtIn {
            isBusy = true
            errorMessage = nil
            status = .connecting
            LocalHTTPConnectProxy.shared.start()
            isBusy = false
            return
        }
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
        if backend == .localDevVPN {
            requestLocalDevVPN(command: .disable)
            return
        }
        if backend == .builtIn {
            isBusy = true
            errorMessage = nil
            status = .disconnecting
            LocalHTTPConnectProxy.shared.stop()
            isBusy = false
            return
        }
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

    /// Starts SideStore's existing EMProxy implementation from the Minimuxer
    /// dependency. EMProxy supplies the WireGuard/lockdown loopback component;
    /// it does not create or replace the VPN provider itself.
    private func startEMProxy() async throws {
        guard !isEMProxyRunning else { return }
        await bindConnectionConfig()
        let config = ConnectionConfig.shared
        let overrideIP = config.overrideTunnelPeerIp.trimmingCharacters(in: .whitespacesAndNewlines)
        let handshakePeer = !overrideIP.isEmpty ? overrideIP : (config.tunnelPeerIp ?? "")
        minimuxer.emproxy.setHandshakeClient(
            host: handshakePeer,
            port: AppConstants.Minimuxer.lockdowndPort,
            enabled: !handshakePeer.isEmpty
        )
        try await minimuxer.emproxy.start(
            host: AppConstants.Minimuxer.empServerHost,
            port: AppConstants.Minimuxer.empServerPort
        )
        isEMProxyRunning = true
    }

    private func stopEMProxy() async {
        guard isEMProxyRunning else { return }
        do {
            try await minimuxer.emproxy.stop()
            isEMProxyRunning = false
        } catch {
            errorMessage = "Couldn't stop EMProxy: \\(error.localizedDescription)"
        }
    }

    /// Opens LocalDevVPN's documented URL API. Its callback means the command
    /// was handed off; it is not proof that iOS completed the VPN transition.
    private func requestLocalDevVPN(command: LocalDevVPNCommand) {
        guard !isBusy else { return }
        let action = command == .enable ? "enable" : "disable"
        var components = URLComponents()
        components.scheme = "localdevvpn"
        components.host = action
        components.queryItems = [URLQueryItem(name: "scheme", value: localDevVPNCallbackScheme)]
        guard let url = components.url else {
            errorMessage = "Couldn't create the LocalDevVPN command URL."
            return
        }

        isBusy = true
        status = .connecting
        errorMessage = nil
        localDevVPNFeedback = command == .enable ? "Opening LocalDevVPN…" : "Requesting disconnect…"
        pendingLocalDevVPNCommand = command
        let token = UUID()
        localDevVPNRequestToken = token

        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            Task { @MainActor [weak self] in
                guard let self, self.localDevVPNRequestToken == token else { return }
                guard !opened else { return }
                self.localDevVPNRequestToken = nil
                self.pendingLocalDevVPNCommand = nil
                self.isBusy = false
                self.status = .disconnected
                self.localDevVPNFeedback = nil
                self.errorMessage = "Couldn't open LocalDevVPN. Make sure it is installed."
            }
        }

        // LocalDevVPN normally calls back after one second. Avoid locking the
        // controls if the user cancels or its callback cannot be opened.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.localDevVPNRequestToken == token else { return }
            self.localDevVPNRequestToken = nil
            self.pendingLocalDevVPNCommand = nil
            self.isBusy = false
            self.status = .disconnected
            self.localDevVPNFeedback = "No callback received — check LocalDevVPN manually"
        }
    }

    func handleCallback(_ url: URL) {
        guard url.scheme?.lowercased() == localDevVPNCallbackScheme,
              localDevVPNRequestToken != nil,
              let command = pendingLocalDevVPNCommand else { return }

        localDevVPNRequestToken = nil
        pendingLocalDevVPNCommand = nil
        isBusy = true
        status = .disconnected
        Task { @MainActor [weak self] in
            guard let self else { return }
            if command == .enable {
                do {
                    try await self.startEMProxy()
                    self.localDevVPNFeedback = "EMProxy running — verify LocalDevVPN is connected"
                } catch {
                    self.localDevVPNFeedback = "LocalDevVPN handoff returned, but EMProxy failed to start"
                    self.errorMessage = "Couldn't start EMProxy: \\(error.localizedDescription)"
                }
            } else {
                await self.stopEMProxy()
                self.localDevVPNFeedback = "Disconnect requested — verify LocalDevVPN is disconnected"
            }
            self.isBusy = false
        }
    }

    private func configuredManager() async throws -> NETunnelProviderManager {
        let managers = try await Self.loadAllManagers()
        let existing = managers.first { candidate in
            (candidate.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == backend.providerBundleIdentifier
        }
        let manager = existing ?? NETunnelProviderManager()
        let tunnelProtocol = (manager.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
        tunnelProtocol.providerBundleIdentifier = backend.providerBundleIdentifier
        tunnelProtocol.serverAddress = "LocalStore local device tunnel"
        tunnelProtocol.providerConfiguration = [
            "TunnelIfaceIP": interfaceAddress,
            "TunnelPeerIP": peerAddress
        ]
        manager.protocolConfiguration = tunnelProtocol
        manager.localizedDescription = "LocalStore Built-In Tunnel"
        manager.isEnabled = true
        manager.isOnDemandEnabled = false
        return manager
    }

    private static func loadAllManagers() async throws -> [NETunnelProviderManager] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[NETunnelProviderManager], Error>) in
            NETunnelProviderManager.loadAllFromPreferences { managers, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: managers ?? []) }
            }
        }
    }

    private static func save(_ manager: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            manager.saveToPreferences { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private static func reload(_ manager: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            manager.loadFromPreferences { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private static func friendlyMessage(for error: Error) -> String {
        if let error = error as? TunnelError { return error.localizedDescription }
        let nsError = error as NSError
        if nsError.domain == NEVPNErrorDomain {
            return "iOS couldn't start this tunnel (\(nsError.localizedDescription)). Check that its provider and signing profile include the Packet Tunnel entitlement."
        }
        return "Couldn't connect: \(error.localizedDescription)"
    }

    private enum TunnelError: LocalizedError {
        case localDevVPNNotConfigured
        var errorDescription: String? {
            "LocalDevVPN's tunnel configuration wasn't found. Install and connect LocalDevVPN once, then return and refresh."
        }
    }
}
