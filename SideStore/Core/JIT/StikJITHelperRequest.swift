import Foundation

enum StikJITHelperOperation: String, Codable, Sendable {
    case prepare
    case enable
    case resetDDI
}

struct StikJITHelperRequest: Codable, Sendable {
    static let itemKey = "localstore-stikjit-request"

    let operation: StikJITHelperOperation
    let targetPID: Int32?
    let pairingData: Data?
    let script: String
    let forceScript: Bool

    static func prepare(pairingData: Data) -> Self {
        Self(operation: .prepare, targetPID: nil, pairingData: pairingData,
             script: "universal", forceScript: false)
    }

    static func enable(targetPID: Int32, pairingData: Data, script: String, forceScript: Bool) -> Self {
        Self(operation: .enable, targetPID: targetPID, pairingData: pairingData,
             script: script, forceScript: forceScript)
    }

    static var resetDDI: Self {
        Self(operation: .resetDDI, targetPID: nil, pairingData: nil,
             script: "universal", forceScript: false)
    }
}

struct StikJITHelperResponse: Codable, Sendable {
    static let itemKey = "localstore-stikjit-response"
    let success: Bool
    let message: String
    let txmPresent: Bool?
}
