import SwiftUI

struct BuiltInTunnelView: View {
    @StateObject private var tunnelManager = BuiltInTunnelManager.shared
    @State private var interfaceAddress = "10.7.1.1/32"
    @State private var peerAddress = "10.7.0.1/32"

    private let crimson = Color(red: 0.95, green: 0.05, blue: 0.16)

    private var statusColor: Color {
        tunnelManager.backend == .localDevVPN ? .secondary : (tunnelManager.isConnected ? .green : crimson)
    }

    private var statusSymbol: String {
        tunnelManager.backend == .localDevVPN ? "arrowshape.turn.up.right" : (tunnelManager.isConnected ? "network" : "network.slash")
    }

    private var buttonTitle: String {
        switch tunnelManager.status {
        case .connecting: return "Connecting…"
        case .disconnecting: return "Disconnecting…"
        case .connected: return tunnelManager.backend == .localDevVPN ? "Disconnect LocalDevVPN" : "Disconnect Built-In"
        default: return tunnelManager.backend == .localDevVPN ? "Connect LocalDevVPN" : "Connect Built-In"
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
                            .fill(statusColor.opacity(0.13))
                            .frame(width: 92, height: 92)
                        Image(systemName: statusSymbol)
                            .font(.system(size: 38, weight: .medium))
                            .foregroundStyle(statusColor)
                    }

                    VStack(spacing: 5) {
                        Text(tunnelManager.statusTitle)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(tunnelManager.backend == .builtIn
                             ? "Embedded packet tunnel for StikJIT Remote Pairing"
                             : "Controlled through LocalDevVPN URL commands")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    SwiftUI.Button {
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

                    if tunnelManager.backend == .localDevVPN {
                        SwiftUI.Button("Disconnect LocalDevVPN") {
                            Task { await tunnelManager.disconnect() }
                        }
                        .buttonStyle(.bordered)
                        .disabled(!tunnelManager.canToggle)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } header: {
                Text("Tunnel")
            } footer: {
                Text(tunnelManager.backend == .localDevVPN
                     ? "Connect and Disconnect open LocalDevVPN using its documented URL commands, then return here. iOS does not expose another app's private VPN status, so verify the final state in LocalDevVPN or iOS Settings."
                     : "Choose either provider. Disconnect before switching. Built-In starts LocalStore's embedded packet-tunnel extension and routes only the configured peer address. Apple signing and ordinary internet traffic stay outside the tunnel.")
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
                TextField("Interface CIDR", text: $interfaceAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.numbersAndPunctuation)
                TextField("Device peer CIDR", text: $peerAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.numbersAndPunctuation)
                SwiftUI.Button("Save Connection Configuration") {
                    tunnelManager.updateConnectionConfiguration(
                        interfaceAddress: interfaceAddress,
                        peerAddress: peerAddress
                    )
                }
                .disabled(tunnelManager.status == .connected || tunnelManager.status == .connecting || tunnelManager.status == .reasserting)
                LabeledContent("Routing", value: "Configured device peer only")
            } header: {
                Text("Connection details")
            } footer: {
                Text("These address settings apply only to the embedded packet-tunnel provider. LocalDevVPN keeps its own configuration. The LocalDevVPN URL integration only requests that app to connect or disconnect; it does not change its IP settings.")
            }

            Section {
                Label("One-tap LocalDevVPN handoff", systemImage: "arrowshape.turn.up.right")
                Label("Returns to LocalStore after the request", systemImage: "arrow.uturn.backward")
                Label("External VPN status is not readable by iOS apps", systemImage: "info.circle")
            } header: {
                Text("Connection features")
            } footer: {
                Text("LocalDevVPN's URL handler waits briefly and calls back to LocalStore. The callback confirms the handoff only, not that the VPN reached Connected.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("VPN Config")
        .navigationBarTitleDisplayMode(.inline)
        .onOpenURL { url in
            tunnelManager.handleCallback(url)
        }
        .task {
            interfaceAddress = tunnelManager.interfaceAddress
            peerAddress = tunnelManager.peerAddress
            await tunnelManager.refresh()
        }
    }
}
