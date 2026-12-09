//
//  PairingFileManager.swift
//  SideStore
//
//  Created by Magesh K on 17/06/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import UniformTypeIdentifiers
import MinimuxerCommon

public struct PairingFileMetadata: Sendable {
    public let exists: Bool
    public let size: Int64
    public let creationDate: Date?
    public let modificationDate: Date?
}

final class PairingFileManager: NSObject {
    static let shared = PairingFileManager()

    static var supportedContentTypes: [UTType] {
        var types = AppConstants.Pairing.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        types.append(contentsOf: [.propertyList, .xml])
        return types
    }

    var activeProtocol: PairingProtocol {
        minimuxerPairingProtocol()
    }

    var persistedActiveProtocol: PairingProtocol? {
        get { UserDefaults.standard.activePairingProtocol }
        set { UserDefaults.standard.activePairingProtocol = newValue }
    }

    var preferredProtocol: PairingProtocol? {
        get { UserDefaults.standard.preferredPairingProtocol }
        set { UserDefaults.standard.preferredPairingProtocol = newValue }
    }

    nonisolated func pairingFileURL(for mode: PairingProtocol) -> URL {
        let fileName = mode == .rppairing ? AppConstants.Pairing.remotePairingFileName : AppConstants.Pairing.lockdownPairingFileName
        return FileManager.default.documentsDirectory.appendingPathComponent(fileName)
    }

    nonisolated func hasPairingFile(for mode: PairingProtocol) -> Bool {
        guard mode == .rppairing else { return false }
        return FileManager.default.fileExists(atPath: pairingFileURL(for: .rppairing).path)
    }

    nonisolated func hasPairingFile() -> Bool {
        guard !UserDefaults.standard.isPairingReset else { return false }
        return hasPairingFile(for: .rppairing)
    }

    nonisolated func metadata(for mode: PairingProtocol) -> PairingFileMetadata {
        let fileURL = pairingFileURL(for: mode)
        let path = fileURL.path
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else {
            return PairingFileMetadata(exists: false, size: 0, creationDate: nil, modificationDate: nil)
        }
        let attrs = (try? fm.attributesOfItem(atPath: path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let creation = (attrs[.creationDate] as? Date) ?? (attrs[.modificationDate] as? Date)
        let mod = attrs[.modificationDate] as? Date
        return PairingFileMetadata(exists: true, size: size, creationDate: creation, modificationDate: mod)
    }

    nonisolated func fetchPairingFile(for mode: PairingProtocol) -> String? {
        guard mode == .rppairing else { return nil }
        let fileURL = pairingFileURL(for: .rppairing)
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path),
           let contents = try? String(contentsOf: fileURL), !contents.isEmpty 
        {
            return contents
        }
        return nil
    }

    nonisolated func fetchPairingFile(preferred: PairingProtocol? = nil) -> String? {
        guard !UserDefaults.standard.isPairingReset else { return nil }
        // LocalStore targets iOS 17.4+, which uses RemotePairing. Never
        // fall back to the legacy Lockdown pairing record.
        return fetchPairingFile(for: .rppairing)
    }
    
    nonisolated func migratePairingFilesIfNeeded() {
        let fileManager = FileManager.default
        let documents = fileManager.documentsDirectory
        let legacyURL = documents.appendingPathComponent(AppConstants.Pairing.legacyPairingFileName)
        let lockdownURL = documents.appendingPathComponent(AppConstants.Pairing.lockdownPairingFileName)
        let remoteURL = documents.appendingPathComponent(AppConstants.Pairing.remotePairingFileName)

        // Only RemotePairing is supported on LocalStore's iOS 17.4+
        // deployment target. Migrate it from the old combined file when present.
        if let content = try? String(contentsOf: legacyURL), !content.isEmpty,
           let remoteRP = try? PairingFileManager.shared.parse(content: content, preferred: .rppairing) {
            try? remoteRP.rawContent.write(to: remoteURL, atomically: true, encoding: .utf8)
            Self.shared.persistedActiveProtocol = .rppairing
            try? StikJITPairingStore.importLocalStorePairingFileIfAvailable()
            UserDefaults.standard.isPairingReset = false
            debugLog("[PairingFileManager] Migrated RemotePairing file to '\(remoteURL.path)'.")
        }

        // Remove obsolete Lockdown and combined legacy records so they cannot
        // be selected as a fallback by the iOS 17.4+ app.
        try? fileManager.removeItem(at: lockdownURL)
        try? fileManager.removeItem(at: legacyURL)

        if Self.shared.preferredProtocol == .lockdown {
            Self.shared.preferredProtocol = nil
        }
        if Self.shared.persistedActiveProtocol == .lockdown {
            Self.shared.persistedActiveProtocol = nil
        }
    }
    
    @discardableResult
    nonisolated func parse(content: String, preferred: PairingProtocol? = nil) throws -> any PairingFile {
        try PairingFileParser.parse(content: content, preferred: preferred)
    }

    enum PairingFileError: LocalizedError {
        case lockdownNotSupported

        var errorDescription: String? {
            "Lockdown pairing files are not supported. Import a RemotePairing file for iOS 17.4 or later."
        }
    }

    @discardableResult
    func savePairingFile(contents: String, preferred: PairingProtocol? = nil) throws -> any PairingFile {
        let parsed = try parse(content: contents, preferred: preferred)
        guard parsed.mode == .rppairing else {
            throw PairingFileError.lockdownNotSupported
        }
        let destinationURL = pairingFileURL(for: .rppairing)
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try? fm.removeItem(at: destinationURL)
        }
        try contents.write(to: destinationURL, atomically: true, encoding: .utf8)
        if parsed.mode == .rppairing {
            // Keep StikJIT's private copy synchronized whenever SideStore imports
            // or refreshes the RemotePairing record.
            try? StikJITPairingStore.importLocalStorePairingFileIfAvailable()
        }
        debugLog("[PairingFile] Saved \(parsed.mode.rawValue) pairing file to: \(destinationURL.path)")
        UserDefaults.standard.isPairingReset = false
        return parsed
    }

    func inspectPairingFile(from url: URL) throws -> (content: String, file: any PairingFile) {
        let isSecured = url.startAccessingSecurityScopedResource()
        defer {
            if isSecured {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        guard let content = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        let parsed = try parse(content: content, preferred: nil)
        return (content, parsed)
    }

    func importPairingFile(from url: URL, preferred: PairingProtocol? = nil) throws {
        let (content, _) = try inspectPairingFile(from: url)
        let parsed = try savePairingFile(contents: content, preferred: preferred)
        persistedActiveProtocol = parsed.mode
    }

    func deletePairingFile(for mode: PairingProtocol) {
        guard mode == .rppairing else { return }
        let fileURL = pairingFileURL(for: .rppairing)
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path) {
            try? fm.removeItem(at: fileURL)
            debugLog("[PairingFile] Deleted \(mode.rawValue) pairing file: \(fileURL.path)")
        }
        if mode == persistedActiveProtocol {
            persistedActiveProtocol = nil
        }
    }

    func resetAllPairingFiles() {
        let fm = FileManager.default
        let files = [
            AppConstants.Pairing.lockdownPairingFileName,
            AppConstants.Pairing.remotePairingFileName,
            AppConstants.Pairing.legacyPairingFileName
        ]
        for name in files {
            let path = fm.documentsDirectory.appendingPathComponent(name)
            if fm.fileExists(atPath: path.path) {
                try? fm.removeItem(at: path)
            }
        }
        UserDefaults.standard.isPairingReset = true
        persistedActiveProtocol = nil
        debugLog("[PairingFile] Reset all pairing files.")
    }
}
