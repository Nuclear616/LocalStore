import SwiftUI

struct BuiltInTunnelView: View {
    @StateObject private var tunnelManager = BuiltInTunnelManager.shared

    private let crimson = Color(red: 0.95, green: 0.05, blue: 0.16)

    private var statusColor: Color {
        tunnelManager.isConnected ? .green : .secondary
    }

    private var buttonTitle: String {
        switch tunnelManager.status {
        case .connecting:
            return "Connecting…"
        case .disconnecting:
            return "Disconnecting…"
        case .connected:
            return "Disconnect"
        default:
            return "Connect"
        }
    }

    var body: some View {
        List {
            Section {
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

                        Text("Local device tunnel")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        Task {
                            await tunnelManager.toggleConnection()
                        }
                    } label: {
                        HStack(spacing: 9) {
                            if tunnelManager.isBusy || tunnelManager.status == .connecting || tunnelManager.status == .disconnecting {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: tunnelManager.isConnected ? "stop.fill" : "power")
                            }

                            Text(buttonTitle)
                                .fontWeight(.semibold)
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
            }

            if let errorMessage = tunnelManager.errorMessage {
                Section {
                    Label {
                        Text(errorMessage)
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }

            Section {
                LabeledContent("Status", value: tunnelManager.statusTitle)
                LabeledContent("Interface", value: "10.7.1.1/32")
                LabeledContent("Device peer", value: "10.7.0.1/32")
                LabeledContent("Routing", value: "Local device only")
            } header: {
                Text("Connection details")
            } footer: {
                Text("Only the local device peer address is routed through this tunnel. Apple signing requests and other internet traffic continue over your normal Wi-Fi or cellular connection.")
            }

            Section {
                Label("One-tap connection", systemImage: "hand.tap")
                Label("iOS-managed background tunnel", systemImage: "app.badge.checkmark")
                Label("Wi-Fi and cellular internet remain available", systemImage: "antenna.radiowaves.left.and.right")
            } header: {
                Text("Built into LocalStore")
            } footer: {
                Text("The first connection requires iOS to approve and save the VPN configuration. The app and embedded provider must be signed with a provisioning profile that includes Apple's Packet Tunnel entitlement. If that entitlement is unavailable, iOS will reject activation.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Built-In Tunnel")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await tunnelManager.refresh()
        }
    }
}
