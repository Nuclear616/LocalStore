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
    /// and the SideStore (New) server.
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

        debugLog("[AnisetteProvider] Applied one-time LocalStore Anisette recovery: on-device mode disabled, existing overrides persisted, stale ADI provisioning cleared, and SideStore (New) selected.")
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

        if UserDefaults.standard.useOnDeviceAnisette {
            debugLog("[AnisetteProvider] Fetching anisette via On-Device Anisette (ODA)...")
            do {
                return try await OnDeviceAnisetteManager.shared.fetchAnisetteData()
            } catch {
                guard isApplePTMTKUnauthorized(error) else {
                    throw error
                }

                // A PTM/TK 401 commonly means the cached ADI provisioning blob is no
                // longer accepted by Apple. Do not send that same rejected blob to the
                // remote provider: clear it so the remote ADI flow can provision afresh.
                UserDefaults.standard.useOnDeviceAnisette = false
                AnisetteConfigManager.shared.anisetteAdiBlob = nil
                SideSign.AnisetteDataManager.shared.clearCache()
                debugLog("[AnisetteProvider] On-device Apple PTM/TK returned HTTP 401. Cleared the cached ADI blob and switching to remote Anisette provisioning.")
                do {
                    return try await fetchRemote(handler: handler, forcePreferredServer: true)
                } catch {
                    debugLog("[AnisetteProvider] Remote Anisette fallback also failed after clearing the rejected ADI blob: \\(error)")
                    throw error
                }
            }
        } else {
            debugLog("[AnisetteProvider] Fetching anisette via the selected remote SideStore (New) server...")
            return try await fetchRemote(handler: handler, forcePreferredServer: true)
        }
    }

    private static func fetchRemote(handler: AnisetteServerHandler? = nil, forcePreferredServer: Bool = false) async throws -> ALTAnisetteData {
        let preferredServer = AppConstants.Anisette.Servers.defaultServerURL
        var serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        serverUrlStrings.removeAll { $0 == preferredServer }
        serverUrlStrings.insert(preferredServer, at: 0)
        if forcePreferredServer {
            UserDefaults.standard.menuAnisetteURL = preferredServer
            debugLog("[AnisetteProvider] Forcing the configured SideStore (New) server after on-device PTM/TK authorization failed.")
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
