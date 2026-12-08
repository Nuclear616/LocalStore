import Foundation
import Darwin

@MainActor
enum StikJITHelperClient {
    enum ClientError: LocalizedError {
        case unsupportedOS
        case liveContainer
        case helperMissing
        case extensionUnavailable
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .unsupportedOS: return "Built-in StikJIT requires iOS 17.4 or later."
            case .liveContainer: return "Built-in StikJIT is unavailable inside LiveContainer."
            case .helperMissing: return "The StikJIT helper extension is missing. Reinstall LocalStore and keep its app extensions."
            case .extensionUnavailable: return "iOS could not start the StikJIT helper extension."
            case .invalidResponse: return "The StikJIT helper returned an invalid response."
            }
        }
    }

    private static var runningRequests: [StikJITExtensionRequest] = []

    static var unavailableReason: String? {
        guard #available(iOS 17.4, *) else { return ClientError.unsupportedOS.localizedDescription }
        if getenv("LC_HOME_PATH") != nil { return ClientError.liveContainer.localizedDescription }
        guard helperIdentifier != nil else { return ClientError.helperMissing.localizedDescription }
        return nil
    }

    private static var helperIdentifier: String? {
        guard let plugins = Bundle.main.builtInPlugInsURL else { return nil }
        let helperURL = plugins.appendingPathComponent("StikJITHelper.appex", isDirectory: true)
        return Bundle(url: helperURL)?.bundleIdentifier
    }

    static func send(
        _ request: StikJITHelperRequest,
        completion: @escaping (Result<StikJITHelperResponse, Error>) -> Void
    ) {
        guard #available(iOS 17.4, *) else {
            completion(.failure(ClientError.unsupportedOS))
            return
        }
        guard getenv("LC_HOME_PATH") == nil else {
            completion(.failure(ClientError.liveContainer))
            return
        }
        guard let identifier = helperIdentifier else {
            completion(.failure(ClientError.helperMissing))
            return
        }

        if NSClassFromString("NSExtension") == nil {
            _ = dlopen("/System/Library/Frameworks/ExtensionFoundation.framework/ExtensionFoundation", RTLD_NOW)
        }
        guard let extensionClass = NSClassFromString("NSExtension") else {
            completion(.failure(ClientError.extensionUnavailable))
            return
        }

        let factory = unsafeBitCast(extensionClass as AnyObject, to: NSExtensionClassShim.self)
        let extensionObject: AnyObject
        do {
            extensionObject = try factory.`extension`(withIdentifier: identifier)
        } catch {
            completion(.failure(error))
            return
        }

        guard let data = try? JSONEncoder().encode(request) else {
            completion(.failure(ClientError.invalidResponse))
            return
        }

        let helperRequest = StikJITExtensionRequest(
            extensionObject: extensionObject,
            operation: request.operation.rawValue,
            completion: completion
        )
        runningRequests.append(helperRequest)
        helperRequest.begin(payload: data, identifier: identifier)
    }

    fileprivate static func finished(_ request: StikJITExtensionRequest) {
        runningRequests.removeAll { $0 === request }
    }
}

@objc private protocol NSExtensionClassShim {
    @objc(extensionWithIdentifier:error:)
    func `extension`(withIdentifier identifier: String) throws -> AnyObject
}

@objc private protocol NSExtensionShim {
    @objc(beginExtensionRequestWithInputItems:completion:)
    func beginExtensionRequest(withInputItems items: [Any], completion: @escaping (NSUUID?) -> Void)
    @objc(pidForRequestIdentifier:)
    func pid(forRequestIdentifier identifier: NSUUID) -> Int32
    @objc(setRequestCompletionBlock:)
    func setRequestCompletionBlock(_ block: @escaping (NSUUID?, [Any]?) -> Void)
    @objc(setRequestCancellationBlock:)
    func setRequestCancellationBlock(_ block: @escaping (NSUUID?, NSError?) -> Void)
    @objc(setRequestInterruptionBlock:)
    func setRequestInterruptionBlock(_ block: @escaping (NSUUID?) -> Void)
}

@MainActor
private final class StikJITExtensionRequest {
    private let shim: NSExtensionShim
    private let extensionObject: AnyObject
    private let operation: String
    private var completion: ((Result<StikJITHelperResponse, Error>) -> Void)?

    init(
        extensionObject: AnyObject,
        operation: String,
        completion: @escaping (Result<StikJITHelperResponse, Error>) -> Void
    ) {
        self.extensionObject = extensionObject
        self.shim = unsafeBitCast(extensionObject, to: NSExtensionShim.self)
        self.operation = operation
        self.completion = completion
    }

    func begin(payload: Data, identifier: String) {
        shim.setRequestCompletionBlock { [weak self] _, items in
            let info = (items?.first as? NSExtensionItem)?.userInfo
            let responseData = info?[StikJITHelperResponse.itemKey] as? Data
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.receive(responseData) }
            }
        }
        shim.setRequestCancellationBlock { [weak self] _, error in
            let message = error?.localizedDescription ?? "The helper request was cancelled."
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.finish(.failure(NSError(domain: "LocalStore.StikJIT", code: 1,
                                                  userInfo: [NSLocalizedDescriptionKey: message])))
                }
            }
        }
        shim.setRequestInterruptionBlock { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.finish(.failure(NSError(domain: "LocalStore.StikJIT", code: 2,
                                                  userInfo: [NSLocalizedDescriptionKey: "The StikJIT helper stopped unexpectedly."])))
                }
            }
        }

        let item = NSExtensionItem()
        item.userInfo = [StikJITHelperRequest.itemKey: payload]
        shim.beginExtensionRequest(withInputItems: [item]) { [weak self] requestID in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard let requestID else {
                        self.finish(.failure(StikJITHelperClient.ClientError.extensionUnavailable))
                        return
                    }
                    NSLog("[LocalStore StikJIT] helper started: %@ pid=%d", identifier, self.shim.pid(forRequestIdentifier: requestID))
                }
            }
        }
    }

    private func receive(_ payload: Data?) {
        guard let payload,
              let response = try? JSONDecoder().decode(StikJITHelperResponse.self, from: payload) else {
            finish(.failure(StikJITHelperClient.ClientError.invalidResponse))
            return
        }
        finish(.success(response))
    }

    private func finish(_ result: Result<StikJITHelperResponse, Error>) {
        guard let completion else { return }
        self.completion = nil
        StikJITHelperClient.finished(self)
        completion(result)
    }
}
