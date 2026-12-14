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

    /// Use StikJIT's default RSD configuration so normal port discovery and
    /// the LocalDevVPN endpoint (10.7.0.1) are used instead of forced localhost.
    private static func prepareDevice(
        pairingFile: URL,
        paths: DDIPaths,
        progress: @escaping (StikJIT.PreparationStage) -> Void
    ) -> StikJIT.JITReadiness {
        StikJIT.prepareDevice(
            pairingFile: pairingFile,
            paths: paths,
            progress: progress
        )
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
                let readiness = Self.prepareDevice(
                    pairingFile: pairingURL,
                    paths: paths,
                    progress: { stage in
                        NSLog("[LocalStore StikJIT] prepare stage: %@", String(describing: stage))
                    }
                )
                switch readiness {
                case .ready(let security):
                    return StikJITHelperResponse(
                        success: true,
                        message: "The device is reachable and its Developer Disk Image is ready.",
                        txmPresent: security.isTXMPresent
                    )
                case .unreachable(let reason), .preparationFailed(let reason):
                    return StikJITHelperResponse(
                        success: false,
                        message: reason,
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
                let readiness = Self.prepareDevice(
                    pairingFile: pairingURL,
                    paths: paths,
                    progress: { stage in
                        NSLog("[LocalStore StikJIT] prepare stage: %@", String(describing: stage))
                    }
                )
                switch readiness {
                case .ready:
                    break
                case .unreachable(let reason), .preparationFailed(let reason):
                    throw NSError(domain: "LocalStore.StikJIT", code: 14,
                                  userInfo: [NSLocalizedDescriptionKey: reason])
                @unknown default:
                    throw NSError(domain: "LocalStore.StikJIT", code: 15,
                                  userInfo: [NSLocalizedDescriptionKey: "StikJIT returned an unknown preparation state."])
                }
                let script: StikJIT.Script
                switch request.script.lowercased() {
                case "geode":
                    guard let scriptURL = Bundle.main.url(forResource: "Geode", withExtension: "js") else {
                        throw NSError(domain: "LocalStore.StikJIT", code: 17,
                                      userInfo: [NSLocalizedDescriptionKey: "The bundled Geode.js JIT script is missing from the helper extension."])
                    }
                    script = .custom(scriptURL)
                case "legacy":
                    script = .legacy
                default:
                    script = .universal
                }
                try StikJIT.enableJIT(
                    targetPID: targetPID,
                    pairingFile: pairingURL,
                    ddiPaths: paths,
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
                    message: "StikJIT completed for process \(targetPID).",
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
