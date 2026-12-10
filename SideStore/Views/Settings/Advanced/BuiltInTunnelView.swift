import SwiftUI

/// Transitional settings screen for the RemotePairing relay.
/// This intentionally does not start NEPacketTunnelProvider or claim a relay
/// is connected until the relay protocol and server are implemented.
struct BuiltInTunnelView: View {
    @AppStorage("LocalStore.RemoteRelay.URL") private var relayURL = ""
    @State private var validationMessage: String?
    @State private var isSaving = false

    private var normalizedURL: URL? {
        guard let url = URL(string: relayURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              url.host != nil,
              url.user == nil,
              url.password == nil else { return nil }
        return url
    }

    var body: some View {
        Form {
            Section {
                Label("Remote Pairing relay", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.headline)
                Text("This replaces the non-working Built-In VPN configuration. The relay will use LocalStore's normal HTTPS connection and will not install a VPN profile.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Relay server") {
                TextField("https://relay.example.com", text: $relayURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                Button("Save Relay Address") {
                    relayURL = relayURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    validationMessage = normalizedURL == nil
                        ? "Enter a valid HTTPS relay address."
                        : "Relay address saved. The relay service is not connected yet."
                }
                .disabled(relayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section {
                Label("Apple signing stays direct", systemImage: "checkmark.circle")
                Label("No Packet Tunnel entitlement required", systemImage: "checkmark.circle")
                Label("RemotePairing / StikJIT transport is not active yet", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            } footer: {
                Text("A server address alone cannot provide remote pairing. LocalStore still needs the matching authenticated relay server and RemotePairing/CDTunnel transport. Until that is deployed and tested, StikJIT will not work over this screen.")
            }

            if let validationMessage {
                Section {
                    Text(validationMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Remote Relay")
        .navigationBarTitleDisplayMode(.inline)
    }
}
