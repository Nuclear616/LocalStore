//
//  StikJITPairingStore.swift
//  LocalStore
//
//  Stores the user-imported pairing record required by StikJIT.
//  Pairing records contain sensitive device credentials and must never be logged
//  or committed to the repository.
//

import Foundation

enum StikJITPairingStore {
    private static let directoryName = "StikJIT"
    private static let pairingFileName = "pairingFile.plist"

    static var directoryURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    static var pairingFileURL: URL {
        directoryURL.appendingPathComponent(pairingFileName, isDirectory: false)
    }

    static var hasPairingFile: Bool {
        FileManager.default.fileExists(atPath: pairingFileURL.path)
    }

    /// Copies LocalStore's existing RemotePairing record into StikJIT's
    /// expected location. The pairing data remains local and is never logged.
    /// Lockdown pairing records are intentionally not copied: StikJIT needs
    /// the RemotePairing record used by the iOS 17.4+ flow.
    @discardableResult
    static func importLocalStorePairingFileIfAvailable(overwriteExisting: Bool = false) throws -> Bool {
        // Preserve a pairing file explicitly imported by the user (for example,
        // one generated with idevice_pair) during automatic view startup.
        guard overwriteExisting || !hasPairingFile else { return false }
        let localStoreURL = PairingFileManager.shared.pairingFileURL(for: .rppairing)
        guard FileManager.default.fileExists(atPath: localStoreURL.path) else {
            return false
        }

        try importPairingFile(from: localStoreURL)
        return true
    }

    /// Imports a pairing record from Files or another document provider.
    /// The record is parsed before being stored and is never logged.
    static func importPairingFile(from sourceURL: URL) throws {
        let didAccessSecurityScopedResource = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScopedResource {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let data = try Data(contentsOf: sourceURL, options: [.mappedIfSafe])
        let propertyList = try PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: nil
        )

        guard let pairing = propertyList as? [String: Any],
              let publicKey = pairing["public_key"] as? Data, publicKey.count == 32,
              let privateKey = pairing["private_key"] as? Data, privateKey.count == 32,
              let identifier = pairing["identifier"] as? String, !identifier.isEmpty,
              let altIRK = pairing["alt_irk"] as? Data, altIRK.count == 16 else {
            throw PairingFileError.invalidFormat
        }

        // Keep only the four RemotePairing fields. The original pairing record may also retain
        // classic Lockdown keys in a combined plist; StikJIT's RPPairing parser
        // must receive a pure RemotePairing record.
        let remotePairing: [String: Any] = [
            "public_key": publicKey,
            "private_key": privateKey,
            "identifier": identifier,
            "alt_irk": altIRK
        ]
        let sanitizedData = try PropertyListSerialization.data(
            fromPropertyList: remotePairing,
            format: .xml,
            options: 0
        )

        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )

        // Atomic replacement prevents a failed import from corrupting an
        // existing pairing record. Complete file protection limits access
        // while the device is locked.
        try sanitizedData.write(
            to: pairingFileURL,
            options: [.atomic, .completeFileProtectionUnlessOpen]
        )
    }

    static func removePairingFile() throws {
        guard hasPairingFile else { return }
        try FileManager.default.removeItem(at: pairingFileURL)
    }

    enum PairingFileError: LocalizedError {
        case invalidFormat

        var errorDescription: String? {
            switch self {
            case .invalidFormat:
                return "The selected file is not a valid pairing property list."
            }
        }
    }
}
