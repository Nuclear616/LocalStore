import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Darwin

private struct StikJITAppItem: Identifiable {
    let id: String
    let name: String
    let bundleIdentifier: String
    let icon: UIImage?
    let script: String
}

private struct StikJITContainerAppItem: Identifiable {
    let id: String
    let url: URL
    let name: String
    let bundleIdentifier: String
    let icon: UIImage?
    let script: String
}

@MainActor
struct StikJITView: View {
    @State private var apps: [StikJITAppItem] = []
    @State private var containerApps: [StikJITContainerAppItem] = []
    @AppStorage("stikJITExperimentalContainerAppsEnabled") private var experimentalContainerAppsEnabled = false
    @State private var isLoading = true
    @State private var busyBundleID: String?
    @State private var isPreparing = false
    @State private var isImportingPairingFile = false
    @State private var pairingFileError: String?
    @State private var operationError: String?
    @State private var statusMessage: String?
    @AppStorage("stikJITForceScript") private var forceScript = false
    @State private var txmPresent: Bool?

    var body: some View {
        List {
            Section {
                if let unavailableReason = StikJITHelperClient.unavailableReason {
                    Text(unavailableReason)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Label(
                        StikJITPairingStore.hasPairingFile ? "Pairing file ready" : "Pairing file missing",
                        systemImage: StikJITPairingStore.hasPairingFile ? "checkmark.circle.fill" : "exclamationmark.circle"
                    )
                    .foregroundStyle(StikJITPairingStore.hasPairingFile ? .green : .secondary)
                    Spacer()
                    SwiftUI.Button(action: { syncPairingFile() }) {
                        Text("Sync")
                            .font(Font.subheadline.weight(.semibold))
                    }
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Label(
                    txmPresent.map { $0 ? "TXM detected" : "TXM not detected" } ?? "TXM status unknown",
                    systemImage: txmPresent.map { $0 ? "checkmark.circle" : "exclamationmark.circle" } ?? "questionmark.circle"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)

                Toggle("Force JIT script", isOn: $forceScript)

                HStack {
                    SwiftUI.Button {
                        prepareDevice()
                    } label: {
                        if isPreparing { ProgressView() } else { Label("Prepare Device", systemImage: "wrench.and.screwdriver") }
                    }
                    .disabled(isPreparing || !StikJITPairingStore.hasPairingFile)

                    Spacer()

                    SwiftUI.Button("Import File") { isImportingPairingFile = true }
                        .font(.subheadline)
                }

                SwiftUI.Button(role: .destructive) {
                    resetDDI()
                } label: {
                    Label("Reset Developer Disk Image Cache", systemImage: "arrow.counterclockwise")
                }
                .disabled(isPreparing || busyBundleID != nil)
            } header: {
                Text("Device Setup")
            } footer: {
                Text("Requirements: iOS 17.4 or later, Developer Mode, a valid RemotePairing file, and a target app signed with get-task-allow. StikJIT uses its default Remote Pairing endpoint and port discovery. Remote relay support is under development; the old Built-In VPN path is no longer used. Apple ID sign-in and app signing use direct HTTPS and do not require a relay.")
            }

            Section {
                Toggle("Experimental Container App Support", isOn: $experimentalContainerAppsEnabled)
                if experimentalContainerAppsEnabled {
                    if containerApps.isEmpty {
                        Text("No imported Container Apps. Import an IPA from the Container Apps tab first.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(containerApps) { app in
                            SwiftUI.Button {
                                enableJIT(forContainerApp: app)
                            } label: {
                                HStack(spacing: 12) {
                                    Group {
                                        if let icon = app.icon {
                                            Image(uiImage: icon).resizable().scaledToFit()
                                        } else {
                                            Image(systemName: "shippingbox.fill").resizable().scaledToFit().padding(8)
                                        }
                                    }
                                    .frame(width: 42, height: 42)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(app.name).font(.body.weight(.semibold))
                                        Text(app.bundleIdentifier)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Text("Enable JIT for LiveContainer host")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 6)
                                    if busyBundleID == app.id {
                                        ProgressView()
                                    } else {
                                        Text("Enable JIT")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .background(Color(red: 0.95, green: 0.05, blue: 0.16), in: Capsule())
                                    }
                                }
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(busyBundleID != nil || isPreparing || !StikJITPairingStore.hasPairingFile || StikJITHelperClient.unavailableReason != nil)
                        }
                    }
                }
            } header: {
                Text("LiveContainer (Experimental)")
            } footer: {
                Text("LiveContainer runs guest code inside its host process rather than as a separately registered iOS app. This option applies JIT to LocalStore's host process so a guest runtime can use it. It does not itself launch a guest app; the LiveContainer guest loader must be present and the guest must be started separately. Requires a valid pairing file and a host signed with get-task-allow.")
            }

            Section {
                if isLoading {
                    HStack { Spacer(); ProgressView("Loading installed apps…"); Spacer() }
                } else if apps.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "app.dashed")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary)
                        Text("No LocalStore Apps")
                            .font(.headline)
                        Text("Install an app through LocalStore and it will appear here.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                } else {
                    ForEach(apps) { app in
                        SwiftUI.Button {
                            enableJIT(for: app)
                        } label: {
                            HStack(spacing: 12) {
                                Group {
                                    if let icon = app.icon {
                                        Image(uiImage: icon).resizable().scaledToFit()
                                    } else {
                                        Image(systemName: "app.fill").resizable().scaledToFit().padding(8)
                                    }
                                }
                                .frame(width: 42, height: 42)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(app.name).font(.body.weight(.semibold))
                                    Text(app.bundleIdentifier)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(app.script + ".js · Tap to launch and enable")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 6)

                                if busyBundleID == app.id {
                                    ProgressView()
                                } else {
                                    Text("Enable JIT")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(Color(red: 0.95, green: 0.05, blue: 0.16), in: Capsule())
                                }
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(busyBundleID != nil || isPreparing || !StikJITPairingStore.hasPairingFile || StikJITHelperClient.unavailableReason != nil)
                    }
                }
            } header: {
                Text("Installed Apps")
            } footer: {
                Text("Tap Enable JIT to launch the selected app through Remote Pairing, obtain its device-side process ID, and run the selected script. Apps must be signed with get-task-allow and support the selected JIT script. On iOS 26 and later, apps also need the JIT26 breakpoint protocol.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("StikJIT")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            syncPairingFileQuietly()
            await loadApps()
            await loadContainerApps()
        }
        .fileImporter(
            isPresented: $isImportingPairingFile,
            allowedContentTypes: [.data, .propertyList],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                try StikJITPairingStore.importPairingFile(from: url)
                statusMessage = "Pairing file imported."
            } catch {
                pairingFileError = error.localizedDescription
            }
        }
        .alert("StikJIT", isPresented: Binding(
            get: { operationError != nil },
            set: { if !$0 { operationError = nil } }
        )) {
            SwiftUI.Button("OK", role: .cancel) { operationError = nil }
        } message: {
            Text(operationError ?? "")
        }
        .alert("Pairing File", isPresented: Binding(
            get: { pairingFileError != nil },
            set: { if !$0 { pairingFileError = nil } }
        )) {
            SwiftUI.Button("OK", role: .cancel) { pairingFileError = nil }
        } message: {
            Text(pairingFileError ?? "")
        }
    }

    private func syncPairingFile() {
        do {
            let copied = try StikJITPairingStore.importLocalStorePairingFileIfAvailable(overwriteExisting: true)
            statusMessage = copied ? "Imported LocalStore's RemotePairing file." :
                (StikJITPairingStore.hasPairingFile ? "Using the saved StikJIT pairing file." : "LocalStore has no RemotePairing file yet.")
        } catch {
            pairingFileError = error.localizedDescription
        }
    }

    private func syncPairingFileQuietly() {
        do {
            if try StikJITPairingStore.importLocalStorePairingFileIfAvailable() {
                statusMessage = "Imported LocalStore's RemotePairing file."
            }
        } catch {
            pairingFileError = error.localizedDescription
        }
    }

    @MainActor
    private func loadApps() async {
        defer { isLoading = false }
        let context = DatabaseManager.shared.persistentContainer.viewContext
        let request = InstalledApp.fetchRequest()
        request.predicate = NSPredicate(format: "isActive == YES")
        request.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]

        do {
            let installed = try context.fetch(request)
            var items: [StikJITAppItem] = []
            for app in installed {
                let icon = try? await app.loadIcon()
                let name = app.name
                let bundleID = app.resignedBundleIdentifier
                let script = Self.defaultScriptName
                items.append(StikJITAppItem(id: bundleID, name: name, bundleIdentifier: bundleID, icon: icon, script: script))
            }
            apps = items
        } catch {
            operationError = "Could not load LocalStore's installed app list: \(error.localizedDescription)"
        }
    }

    private var guestAppsDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LocalStore/GuestApps", isDirectory: true)
    }

    @MainActor
    private func loadContainerApps() async {
        do {
            try FileManager.default.createDirectory(at: guestAppsDirectory, withIntermediateDirectories: true)
            let urls = try FileManager.default.contentsOfDirectory(
                at: guestAppsDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ).filter { $0.pathExtension.lowercased() == "ipa" }
            containerApps = urls.map { url in
                let metadata = GuestAppMetadata.read(from: url)
                return StikJITContainerAppItem(
                    id: url.path,
                    url: url,
                    name: metadata.displayName,
                    bundleIdentifier: metadata.bundleIdentifier ?? "Unknown bundle identifier",
                    icon: metadata.icon,
                    script: Self.isGeode(name: metadata.displayName, bundleIdentifier: metadata.bundleIdentifier) ? "geode" : Self.defaultScriptName
                )
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            operationError = "Could not load Container Apps for experimental JIT: \\(error.localizedDescription)"
        }
    }

    /// LiveContainer guests are loaded into the host process. The PID to attach
    /// to is therefore LocalStore's process, not the guest IPA's bundle ID.
    /// The helper extension performs the attach from a separate process.
    private func enableJIT(forContainerApp app: StikJITContainerAppItem) {
        guard StikJITPairingStore.hasPairingFile else {
            operationError = "Import or sync a RemotePairing file first."
            return
        }
        guard StikJITHelperClient.unavailableReason == nil else {
            operationError = StikJITHelperClient.unavailableReason
            return
        }
        busyBundleID = app.id
        statusMessage = "Enabling JIT for the LocalStore guest host before running \\(app.name)…"
        Task {
            do {
                let data = try Data(contentsOf: StikJITPairingStore.pairingFileURL)
                let hostPID = getpid()
                let request = StikJITHelperRequest.enable(
                    targetPID: hostPID,
                    pairingData: data,
                    script: app.script,
                    forceScript: forceScript
                )
                let response = try await send(request)
                txmPresent = response.txmPresent
                guard response.success else {
                    throw NSError(domain: "LocalStore.StikJIT", code: 16,
                                  userInfo: [NSLocalizedDescriptionKey: response.message])
                }
                statusMessage = "JIT enabled for LocalStore host process (PID \\(hostPID)). Start \\(app.name) from Container Apps."
            } catch {
                operationError = error.localizedDescription
            }
            busyBundleID = nil
        }
    }

    // Use the maintained universal StikJIT script by default. Apps that need a
    // custom/legacy script must provide a verified app-specific integration; do
    // not guess script compatibility from an app's display name.
    private static let defaultScriptName = "universal"

    private static func isGeode(name: String, bundleIdentifier: String?) -> Bool {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedBundleID = bundleIdentifier?.lowercased() ?? ""
        return normalizedName == "geode" || normalizedBundleID.contains("geode")
    }

    // PID discovery happens on demand through Remote Pairing process control.
    private func prepareDevice() {
        guard StikJITPairingStore.hasPairingFile else {
            operationError = "Import or sync a RemotePairing file first."
            return
        }
        isPreparing = true
        statusMessage = "Preparing device…"
        Task {
            do {
                let data = try Data(contentsOf: StikJITPairingStore.pairingFileURL)
                let response = try await send(.prepare(pairingData: data))
                txmPresent = response.txmPresent
                guard response.success else { throw NSError(domain: "LocalStore.StikJIT", code: 10, userInfo: [NSLocalizedDescriptionKey: response.message]) }
                statusMessage = response.message
            } catch {
                operationError = error.localizedDescription
            }
            isPreparing = false
        }
    }

    private func resetDDI() {
        Task {
            do {
                let response = try await send(.resetDDI)
                guard response.success else { throw NSError(domain: "LocalStore.StikJIT", code: 11, userInfo: [NSLocalizedDescriptionKey: response.message]) }
                statusMessage = response.message
            } catch {
                operationError = error.localizedDescription
            }
        }
    }

    private func enableJIT(for app: StikJITAppItem) {
        guard StikJITPairingStore.hasPairingFile else {
            operationError = "Import or sync a RemotePairing file first."
            return
        }
        busyBundleID = app.id
        statusMessage = "Enabling JIT for \(app.name)…"
        Task {
            do {
                statusMessage = "Launching \(app.name) through Remote Pairing…"
                let pid = try await launchAppForStikJIT(app.bundleIdentifier)
                let data = try Data(contentsOf: StikJITPairingStore.pairingFileURL)
                let request = StikJITHelperRequest.enable(
                    targetPID: pid,
                    pairingData: data,
                    script: app.script,
                    forceScript: forceScript
                )
                statusMessage = "Launched \(app.name) (PID \(pid)). Running \(app.script).js…"
                let response = try await send(request)
                txmPresent = response.txmPresent
                guard response.success else {
                    throw NSError(domain: "LocalStore.StikJIT", code: 12, userInfo: [NSLocalizedDescriptionKey: response.message])
                }
                statusMessage = response.message
            } catch {
                operationError = error.localizedDescription
            }
            busyBundleID = nil
        }
    }

    private func send(_ request: StikJITHelperRequest) async throws -> StikJITHelperResponse {
        try await withCheckedThrowingContinuation { continuation in
            StikJITHelperClient.send(request) { result in
                switch result {
                case .success(let response): continuation.resume(returning: response)
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        }
    }
}
