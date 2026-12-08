//
//  AnisetteProvider.swift
//  SideStore
//
//  Created by Magesh K on 8/9/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import SideSign

enum AnisetteProvider {
    private static let automaticRecoveryKey = "LocalStore.Anisette.automaticRecoveryApplied"

    /// Applies the community-reported recovery sequence once after upgrading:
    /// remote Anisette, persisted interactive/raw overrides, fresh ADI state,
    /// and the Community Anisette Server server.
    private static func applyAutomaticRecoveryIfNeeded() async {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: automaticRecoveryKey) else { return }

        // Set the guard before awaiting so concurrent signing requests cannot
        // run the destructive provisioning reset more than once.
        defaults.set(true, forKey: automaticRecoveryKey)
        defaults.useOnDeviceAnisette = false

        let configManager = AnisetteConfigManager.shared
        let existingConfig = await configManager.loadConfig()
        // saveConfig writes both the JSON file and the UserDefaults overrides;
        // both Anisette Client Configuration views read this same persisted model.
        await configManager.saveConfig(existingConfig)

        configManager.anisetteAdiBlob = nil
        SideSign.AnisetteDataManager.shared.clearCache()
        await AnisetteServersManager.shared.selectRecoveryServer()
        await fetchAndPersistRemoteOverrides()

        debugLog("[AnisetteProvider] Applied one-time LocalStore Anisette recovery: on-device mode disabled, remote server overrides fetched and persisted for both configuration views, stale ADI provisioning cleared, and Community Anisette Server selected.")
    }

    /// Mirrors the UI's "Fetch" + "Save as Overrides" actions automatically.
    /// AnisetteConfigManager persists the resulting model to both JSON and
    /// UserDefaults, so Interactive and Raw JSON configuration stay in sync.
    private static func fetchAndPersistRemoteOverrides() async {
        guard let serverURL = URL(string: AppConstants.Anisette.Servers.defaultServerURL) else { return }

        let endpoint = serverURL.appendingPathComponent("v3").appendingPathComponent("client_info")
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode),
                  let headers = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
                throw NSError(
                    domain: "LocalStore.AnisetteRecovery",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Community Anisette Server returned an invalid client configuration response."]
                )
            }

            let manager = AnisetteConfigManager.shared
            await manager.saveServerHeaders(headers)

            var config = await manager.loadConfig()
            func value(_ keys: [String]) -> String? {
                for key in keys {
                    if let candidate = headers[key], !candidate.isEmpty {
                        return candidate
                    }
                }
                return nil
            }

            if let v = value(["client_info", "clientInfo", "X-Mme-Client-Info"]) { config.clientInfo = v }
            if let v = value(["user_agent", "userAgent", "User-Agent"]) { config.userAgent = v }
            if let v = value(["custom_device_id", "customDeviceID", "X-Mme-Device-Id", "deviceUniqueIdentifier"]) { config.customDeviceID = v }
            if let v = value(["custom_local_user_id", "customLocalUserID", "X-Apple-I-MD-LU", "localUserID"]) { config.customLocalUserID = v }
            if let v = value(["custom_locale", "customLocale", "X-Apple-Locale", "locale"]) { config.customLocale = v }
            if let v = value(["custom_time_zone", "customTimeZone", "X-Apple-I-TimeZone", "timeZone"]) { config.customTimeZone = v }
            if let v = value(["custom_serial_number", "customSerialNumber", "X-Apple-I-SRL-NO", "serialNumber"]) { config.customSerialNumber = v }
            if let v = value(["custom_routing_info", "customRoutingInfo", "X-Apple-I-MD-RINFO", "routingInfo"]) { config.customRoutingInfo = v }
            if let v = value(["custom_xcode_version", "customXcodeVersion", "X-Xcode-Version", "xcodeVersion"]) { config.customXcodeVersion = v }

            await manager.saveConfig(config)
            debugLog("[AnisetteProvider] Fetched Community Anisette Server client configuration and saved its overrides to both persistent configuration stores.")
        } catch {
            debugLog("[AnisetteProvider] Could not fetch Community Anisette Server client overrides during automatic recovery; keeping the existing saved configuration. \(error.localizedDescription)")
        }
    }

    private static func isApplePTMTKUnauthorized(_ error: Error) -> Bool {
        var currentError: NSError? = error as NSError
        var inspected = 0

        while let candidate = currentError, inspected < 6 {
            let message = [
                candidate.localizedDescription,
                candidate.localizedFailureReason ?? "",
                candidate.localizedRecoverySuggestion ?? ""
            ].joined(separator: " ").lowercased()

            if message.contains("ptm/tk") &&
                (message.contains("401") || candidate.code == 401) {
                return true
            }

            currentError = candidate.userInfo[NSUnderlyingErrorKey] as? NSError
            inspected += 1
        }

        return false
    }

    static func fetch(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        await applyAutomaticRecoveryIfNeeded()

        // LocalStore uses the remote Anisette provider. On-device Anisette is
        // disabled during automatic recovery and intentionally not linked here.
        UserDefaults.standard.useOnDeviceAnisette = false
        debugLog("[AnisetteProvider] Fetching anisette via the selected remote Community Anisette Server server...")
        return try await fetchRemote(handler: handler, forcePreferredServer: true)
    }

    private static func fetchRemote(handler: AnisetteServerHandler? = nil, forcePreferredServer: Bool = false) async throws -> ALTAnisetteData {
        let preferredServer = AppConstants.Anisette.Servers.defaultServerURL
        var serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        serverUrlStrings.removeAll { $0 == preferredServer }
        serverUrlStrings.insert(preferredServer, at: 0)
        if forcePreferredServer {
            UserDefaults.standard.menuAnisetteURL = preferredServer
            debugLog("[AnisetteProvider] Forcing the configured Community Anisette Server server after on-device PTM/TK authorization failed.")
        }

        let servers = serverUrlStrings.compactMap { URL(string: $0) }
        guard !servers.isEmpty else {
            throw AnisetteError.noServersConfigured
        }

        let lastServer = UserDefaults.standard.menuAnisetteURL
        let startIndex = forcePreferredServer ? 0 : (servers.firstIndex(where: { $0.absoluteString == lastServer }) ?? 0)

        let provider = SideSign.AnisetteDataManager.shared
        let existingBlob = AnisetteConfigManager.shared.anisetteAdiBlob.flatMap { Data(base64Encoded: $0) }
        let identifier = await AnisetteConfigManager.shared.resolveDeviceIdentifier()
        let headers = await AnisetteConfigManager.shared.makeRequestHeaders()

        let (anisetteData, newAdiBlob) = try await provider.fetchAnisetteDataWithFailover(
            servers: UserDefaults.standard.disableAnisetteRotation ? [servers[startIndex]] : servers,
            startIndex: startIndex,
            identifier: identifier,
            existingAdiBlob: existingBlob,
            headers: headers,
            onError: { error in
                if let anisetteError = error as? SideSign.AnisetteError,
                   case .outdatedV1Server(let serverURL, _) = anisetteError {
                    if UserDefaults.standard.defaultServerURL == serverURL.absoluteString {
                        return true
                    }
                    if let handler = handler {
                        let shouldContinue = try await handler.warnOutdatedAnisetteServer()
                        if shouldContinue {
                            UserDefaults.standard.defaultServerURL = serverURL.absoluteString
                        }
                        return shouldContinue
                    }
                }
                return false
            },
            onSuccess: { successfulServer in
                UserDefaults.standard.menuAnisetteURL = successfulServer.absoluteString
                debugLog("[AnisetteProvider] Successfully fetched Anisette data from \(successfulServer.absoluteString)")
            }
        )

        if let freshBlob = newAdiBlob {
            AnisetteConfigManager.shared.anisetteAdiBlob = freshBlob.base64EncodedString()
        }

        return anisetteData
    }
}
