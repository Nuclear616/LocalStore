import SwiftUI

struct BuiltInTunnelView: View {
    @StateObject private var tunnelManager = BuiltInTunnelManager.shared

    private let crimson = Color(red: 0.95, green: 0.05, blue: 0.16)

    private var buttonTitle: String {
        switch tunnelManager.status {
        case .connecting: return "Connecting…"
        case .disconnecting: return "Disconnecting…"
        case .connected: return "Disconnect"
        default: return tunnelManager.backend == .localDevVPN ? "Connect in LocalDevVPN" : "Connect"
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Tunnel provider", selection: Binding(
                    get: { tunnelManager.backend },
                    set: { backend in Task { await tunnelManager.selectBackend(backend) } }
                )) {
                    ForEach(LocalStoreTunnelBackend.allCases) { backend in
                        Text(backend.title).tag(backend)
                    }
                }
                .pickerStyle(.segmented)

                VStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .fill((tunnelManager.isConnected ? Color.green : crimson).opacity(0.13))
                            .frame(width: 92, height: 92)
                        Image(systemName: tunnelManager.isConnected ? "network" : "network.slash")
                            .font(.system(size: 38, weight: .medium))
                            .foregroundStyle(tunnelManager.isConnected ? Color.green : crimson)
                    }

                    VStack(spacing: 5) {
                        Text(tunnelManager.statusTitle)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(tunnelManager.backend == .builtIn ? "LocalStore embedded provider" : "Existing LocalDevVPN provider")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        Task { await tunnelManager.toggleConnection() }
                    } label: {
                        HStack(spacing: 9) {
                            if tunnelManager.isBusy || tunnelManager.status == .connecting || tunnelManager.status == .disconnecting {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: tunnelManager.isConnected ? "stop.fill" : "power")
                            }
                            Text(buttonTitle).fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(tunnelManager.isConnected ? .red : crimson)
                    .disabled(!tunnelManager.canToggle)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } header: {
                Text("Tunnel")
            } footer: {
                Text("Choose either provider. Disconnect before switching. LocalDevVPN must be started and stopped in its own app because iOS isolates VPN configurations between apps.")
            }

            if let errorMessage = tunnelManager.errorMessage {
                Section {
                    Label {
                        Text(errorMessage).font(.footnote).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
            }

            Section {
                LabeledContent("Status", value: tunnelManager.statusTitle)
                LabeledContent("Provider", value: tunnelManager.backend.title)
                LabeledContent("Interface", value: "10.7.1.1/32")
                LabeledContent("Device peer", value: "10.7.0.1/32")
                LabeledContent("Routing", value: "Local device only")
            } header: {
                Text("Connection details")
            } footer: {
                Text("Both providers use LocalDevVPN's established TunnelIfaceIP and TunnelPeerIP configuration keys. The device peer route is local-only; Apple signing and other internet traffic continue over normal Wi-Fi or cellular.")
            }

            Section {
                Label("One-tap connect and disconnect", systemImage: "hand.tap")
                Label("iOS-managed background tunnel", systemImage: "app.badge.checkmark")
                Label("Wi-Fi and cellular support", systemImage: "antenna.radiowaves.left.and.right")
            } header: {
                Text("Connection features")
            } footer: {
                Text("Built-In uses LocalStore’s embedded provider and requires its own authorized Network Extension entitlement and provisioning profile. LocalDevVPN mode uses the same 10.7.0.1 peer expected by StikJIT, but you must connect it in the LocalDevVPN app.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Built-In Tunnel")
        .navigationBarTitleDisplayMode(.inline)
        .task { await tunnelManager.refresh() }
    }
}
