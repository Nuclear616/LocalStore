import Foundation
import ZIPFoundation

/// Prepares an IPA in the directory layout consumed by LiveContainer's
/// LCBootstrap.m. The bootstrap expects Documents/Applications/<selected>/
/// to be the guest .app bundle itself, with LCAppInfo.plist beside Info.plist.
struct GuestAppInstaller {
    struct Installation {
        let appURL: URL
        let bundleIdentifier: String
        let displayName: String
        let launchIdentifier: String
        let containerIdentifier: String
    }

    enum InstallError: LocalizedError {
        case invalidArchive
        case missingApplication
        case invalidInfoPlist
        case missingBundleIdentifier
        case unsafeArchivePath(String)

        var errorDescription: String? {
            switch self {
            case .invalidArchive: return "The IPA archive could not be opened."
            case .missingApplication: return "The IPA does not contain Payload/*.app."
            case .invalidInfoPlist: return "The app's Info.plist is invalid."
            case .missingBundleIdentifier: return "The app does not declare a bundle identifier."
            case .unsafeArchivePath(let path): return "The IPA contains an unsafe file path: \(path)"
            }
        }
    }

    private let fileManager = FileManager.default

    func prepare(from ipaURL: URL) throws -> Installation {
        guard let archive = Archive(url: ipaURL, accessMode: .read) else {
            throw InstallError.invalidArchive
        }

        guard let infoEntry = archive.first(where: {
            $0.path.hasPrefix("Payload/") && $0.path.hasSuffix(".app/Info.plist")
        }) else {
            throw InstallError.missingApplication
        }

        var plistData = Data()
        _ = try archive.extract(infoEntry) { plistData.append($0) }
        guard let info = try PropertyListSerialization.propertyList(
            from: plistData, options: [], format: nil
        ) as? [String: Any] else {
            throw InstallError.invalidInfoPlist
        }
        guard let bundleID = info["CFBundleIdentifier"] as? String,
              !bundleID.isEmpty else {
            throw InstallError.missingBundleIdentifier
        }

        // Keep the selected identifier as a safe single path component. The
        // LiveContainer bootstrap reads the bundle directly from this folder.
        let safeID = bundleID.replacingOccurrences(
            of: "[^A-Za-z0-9.-]", with: "_", options: .regularExpression
        )
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let applications = documents.appendingPathComponent("Applications", isDirectory: true)
        try fileManager.createDirectory(at: applications, withIntermediateDirectories: true)
        let appDestination = applications.appendingPathComponent(safeID, isDirectory: true)

        if fileManager.fileExists(atPath: appDestination.path) {
            try fileManager.removeItem(at: appDestination)
        }
        try fileManager.createDirectory(at: appDestination, withIntermediateDirectories: true)

        let appPath = String(infoEntry.path.dropLast("Info.plist".count))
        do {
            for entry in archive where entry.path.hasPrefix(appPath) {
                let relativePath = String(entry.path.dropFirst(appPath.count))
                guard !relativePath.isEmpty else { continue }
                let components = relativePath.split(separator: "/")
                guard !components.contains(".."), !relativePath.hasPrefix("/") else {
                    throw InstallError.unsafeArchivePath(entry.path)
                }

                let outputURL = appDestination.appendingPathComponent(relativePath).standardizedFileURL
                let basePath = appDestination.standardizedFileURL.path + "/"
                guard outputURL.path.hasPrefix(basePath) else {
                    throw InstallError.unsafeArchivePath(entry.path)
                }

                // Symlinks from an untrusted IPA are intentionally not restored.
                if entry.type == .symlink { continue }
                if entry.type == .directory {
                    try fileManager.createDirectory(at: outputURL, withIntermediateDirectories: true)
                } else {
                    try fileManager.createDirectory(
                        at: outputURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    _ = try archive.extract(entry, to: outputURL)
                }
            }

            guard fileManager.fileExists(atPath: appDestination.appendingPathComponent("Info.plist").path) else {
                throw InstallError.invalidInfoPlist
            }

            // LiveContainer's guest bootstrap requires a data UUID and a
            // container record even for a newly imported guest.
            let containerID = UUID().uuidString
            let dataRoot = documents
                .appendingPathComponent("Data", isDirectory: true)
                .appendingPathComponent("Application", isDirectory: true)
                .appendingPathComponent(containerID, isDirectory: true)
            for path in ["Library/Caches", "Library/Cookies", "Documents", "SystemData"] {
                try fileManager.createDirectory(
                    at: dataRoot.appendingPathComponent(path, isDirectory: true),
                    withIntermediateDirectories: true
                )
            }

            let guestInfo: [String: Any] = [
                "LCDataUUID": containerID,
                "LCContainers": [[
                    "folderName": containerID,
                    "name": "Default",
                    "isolateAppGroup": false
                ]],
                "LCPatchRevision": 0,
                "is32bit": false,
                "dontInjectTweakLoader": true,
                "dontLoadTweakLoader": true,
                "dontSign": true
            ]
            let guestInfoURL = appDestination.appendingPathComponent("LCAppInfo.plist")
            let guestInfoData = try PropertyListSerialization.data(
                fromPropertyList: guestInfo, format: .xml, options: 0
            )
            try guestInfoData.write(to: guestInfoURL, options: .atomic)

            let displayName = (info["CFBundleDisplayName"] as? String)
                ?? (info["CFBundleName"] as? String)
                ?? bundleID
            return Installation(
                appURL: appDestination,
                bundleIdentifier: bundleID,
                displayName: displayName,
                launchIdentifier: safeID,
                containerIdentifier: containerID
            )
        } catch {
            try? fileManager.removeItem(at: appDestination)
            throw error
        }
    }
}