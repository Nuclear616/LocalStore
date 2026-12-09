import SwiftUI

struct BuiltInTunnelView: View {
    private let crimson = Color(red: 0.95, green: 0.05, blue: 0.16)

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "network.badge.shield.half.filled")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(crimson)
                        .frame(width: 44, height: 44)
                        .background(crimson.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Built-In Tunnel")
                            .font(.headline)
                        Text("VPN service not installed")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "circle.dashed")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            } footer: {
                Text("This section will manage LocalStore's own tunnel, replacing the need to keep a separate LocalDevVPN app running.")
            }

            Section {
                Label("Status", systemImage: "power")
                HStack {
                    Text("Connection")
                    Spacer()
                    Text("Not available")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Tunnel address")
                    Spacer()
                    Text("—")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Tunnel")
            }

            Section {
                Label("Packet Tunnel extension", systemImage: "app.extension")
                Label("Network Extension entitlement", systemImage: "checkmark.shield")
                Label("Matching provisioning profile", systemImage: "person.badge.key")
            } header: {
                Text("Setup required")
            } footer: {
                Text("A real VPN cannot be started from the main app alone. LocalStore needs an embedded Network Extension Packet Tunnel target, the Apple Network Extension entitlement, and provisioning that authorizes it. Connect controls will appear after those pieces are implemented and verified.")
            }

            Section {
                Text("StikJIT remains separate and continues to use the currently connected LocalDevVPN until the built-in tunnel is ready.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Built-In Tunnel")
        .navigationBarTitleDisplayMode(.inline)
    }
}
