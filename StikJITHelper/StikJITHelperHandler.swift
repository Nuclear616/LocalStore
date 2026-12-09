import Foundation
import StikJIT

/// Runs StikJIT outside the LocalStore host process so the debugger never
/// attempts to attach to itself. All blocking framework work is serialized.
@objc(StikJITHelperHandler)
final class StikJITHelperHandler: NSObject, NSExtensionRequestHandling {
    private static let workQueue = DispatchQueue(label: "com.nuclearcorez.LocalStore.StikJITHelper")

    func beginRequest(with context: NSExtensionContext) {
        let userInfo = (context.inputItems.first as? NSExtensionItem)?.userInfo
        let payload = userInfo?[StikJITHelperRequest.itemKey] as? Data

        Self.workQueue.async {
            let response: StikJITHelperResponse
            if let payload,
               let request = try? JSONDecoder().decode(StikJITHelperRequest.self, from: payload) {
                response = Self.perform(request)
            } else {
                response = StikJITHelperResponse(
                    success: false,
                    message: "The StikJIT helper received an invalid request.",
                    txmPresent: StikJIT.isTXMPresent
                )
            }

            let item = NSExtensionItem()
            item.userInfo = [
                StikJITHelperResponse.itemKey:
                    (try? JSONEncoder().encode(response)) ?? Data()
            ]
            DispatchQueue.main.async {
                context.completeRequest(returningItems: [item], completionHandler: nil)
            }
        }
    }

    /// Try the device's loopback RSD endpoint first. If iOS does not expose
    /// RemotePairing on 127.0.0.1, retry the conventional 10.7.0.1 endpoint,
    /// which requires LocalDevVPN or another compatible loopback tunnel.
    private static func prepareWithLoopbackFallback(
        pairingFile: URL,
        paths: DDIPaths,
        progress: @escaping (StikJIT.PreparationStage) -> Void
    ) -> (readiness: StikJIT.JITReadiness, configuration: StikJIT.Configuration, transportMessage: String?) {
        let loopback = StikJIT.Configuration(deviceAddress: "127.0.0.1")
        let loopbackReadiness = StikJIT.prepareDevice(
            pairingFile: pairingFile,
            paths: paths,
            configuration: loopback,
            progress: progress
        )

        switch loopbackReadiness {
        case .ready:
            return (loopbackReadiness, loopback, "Connected through 127.0.0.1 loopback; no VPN was used.")
        case .preparationFailed:
            return (loopbackReadiness, loopback, nil)
        case .unreachable(let loopbackReason):
            let fallback = StikJIT.Configuration()
            let fallbackReadiness = StikJIT.prepareDevice(
                pairingFile: pairingFile,
                paths: paths,
                configuration: fallback,
                progress: progress
            )
            switch fallbackReadiness {
            case .ready:
                return (fallbackReadiness, fallback,
                        "Direct loopback was unavailable (\(loopbackReason)); connected through 10.7.0.1. This fallback normally requires LocalDevVPN or a compatible loopback tunnel.")
            case .unreachable(let fallbackReason):
                return (.unreachable(reason: "Direct loopback failed: \(loopbackReason) 10.7.0.1 fallback failed: \(fallbackReason)"),
                        fallback, nil)
            case .preparationFailed(let fallbackReason):
                return (.preparationFailed(reason: "Direct loopback was unreachable: \(loopbackReason) The 10.7.0.1 endpoint was reachable, but DDI preparation failed: \(fallbackReason)"),
                        fallback, nil)
            @unknown default:
                return (.unreachable(reason: "StikJIT returned an unknown fallback preparation state."),
                        fallback, nil)
            }
        @unknown default:
            return (.unreachable(reason: "StikJIT returned an unknown loopback preparation state."),
                    loopback, nil)
        }
    }

    private static func perform(_ request: StikJITHelperRequest) -> StikJITHelperResponse {
        let manager = FileManager.default
        let library = manager.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let cacheRoot = library.appendingPathComponent("StikJIT", isDirectory: true)
        let paths = DDIPaths.default(in: cacheRoot)

        do {
            try manager.createDirectory(at: cacheRoot, withIntermediateDirectories: true)

            if request.operation == .resetDDI {
                try StikJIT.resetCachedDDI(at: paths)
                return StikJITHelperResponse(
                    success: true,
                    message: "Developer Disk Image cache cleared.",
                    txmPresent: StikJIT.isTXMPresent
                )
            }

            guard let pairingData = request.pairingData, !pairingData.isEmpty else {
                throw HelperError.pairingMissing
            }

            let pairingURL = cacheRoot.appendingPathComponent("pairing-\(UUID().uuidString).plist")
            try pairingData.write(to: pairingURL, options: [.atomic, .completeFileProtectionUnlessOpen])
            defer { try? manager.removeItem(at: pairingURL) }

            switch request.operation {
            case .prepare:
                let preparation = Self.prepareWithLoopbackFallback(
                    pairingFile: pairingURL,
                    paths: paths,
                    progress: { stage in
                        NSLog("[LocalStore StikJIT] prepare stage: %@", String(describing: stage))
                    }
                )
                switch preparation.readiness {
                case .ready(let security):
                    return StikJITHelperResponse(
                        success: true,
                        message: preparation.transportMessage ?? "The device is reachable and its Developer Disk Image is ready.",
                        txmPresent: security.isTXMPresent
                    )
                case .unreachable(let reason), .preparationFailed(let reason):
                    return StikJITHelperResponse(
                        success: false,
                        message: preparation.transportMessage ?? reason,
                        txmPresent: StikJIT.isTXMPresent
                    )
                @unknown default:
                    return StikJITHelperResponse(
                        success: false,
                        message: "StikJIT returned an unknown preparation state.",
                        txmPresent: StikJIT.isTXMPresent
                    )
                }

            case .enable:
                guard let targetPID = request.targetPID, targetPID > 0 else {
                    throw HelperError.targetMissing
                }
                let preparation = Self.prepareWithLoopbackFallback(
                    pairingFile: pairingURL,
                    paths: paths,
                    progress: { stage in
                        NSLog("[LocalStore StikJIT] prepare stage: %@", String(describing: stage))
                    }
                )
                let connectionNote: String
                switch preparation.readiness {
                case .ready:
                    connectionNote = preparation.transportMessage.map { $0 + " " } ?? ""
                case .unreachable(let reason), .preparationFailed(let reason):
                    throw NSError(domain: "LocalStore.StikJIT", code: 14,
                                  userInfo: [NSLocalizedDescriptionKey: preparation.transportMessage ?? reason])
                @unknown default:
                    throw NSError(domain: "LocalStore.StikJIT", code: 15,
                                  userInfo: [NSLocalizedDescriptionKey: "StikJIT returned an unknown preparation state."])
                }
                let script: StikJIT.Script = request.script == "legacy" ? .legacy : .universal
                try StikJIT.enableJIT(
                    targetPID: targetPID,
                    pairingFile: pairingURL,
                    ddiPaths: paths,
                    configuration: preparation.configuration,
                    script: script,
                    forceScript: request.forceScript,
                    preparationProgress: { stage in
                        NSLog("[LocalStore StikJIT] prepare stage: %@", String(describing: stage))
                    },
                    progress: { message in
                        NSLog("[LocalStore StikJIT] %@", message)
                    }
                )
                return StikJITHelperResponse(
                    success: true,
                    message: connectionNote + "StikJIT completed for process \(targetPID).",
                    txmPresent: StikJIT.isTXMPresent
                )

            case .resetDDI:
                break
            }
        } catch {
            return StikJITHelperResponse(
                success: false,
                message: error.localizedDescription,
                txmPresent: StikJIT.isTXMPresent
            )
        }

        return StikJITHelperResponse(
            success: false,
            message: "The StikJIT operation could not be completed.",
            txmPresent: StikJIT.isTXMPresent
        )
    }

    private enum HelperError: LocalizedError {
        case pairingMissing
        case targetMissing

        var errorDescription: String? {
            switch self {
            case .pairingMissing:
                return "Import a valid RemotePairing file before using StikJIT."
            case .targetMissing:
                return "Remote Pairing did not provide a valid process ID for the selected app."
            }
        }
    }
}
