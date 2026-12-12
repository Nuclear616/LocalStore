import Foundation
import ZIPFoundation

/// Unpacks an imported IPA into the private guest-runtime staging area.
/// This is preparation only; launching still requires the LiveContainer bootstrap.
struct GuestAppInstaller {
    struct Installation {
        let appURL: URL
        let bundleIdentifier: String
        let displayName: String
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

        let appPath = String(infoEntry.path.dropLast("Info.plist".count))
        let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LocalStore/GuestRuntime/Applications", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        let safeID = bundleID.replacingOccurrences(
            of: "[^A-Za-z0-9.-]", with: "_", options: .regularExpression
        )
        let destination = root.appendingPathComponent(
            "\(safeID)-\(UUID().uuidString)", isDirectory: true
        )
        let appDestination = destination.appendingPathComponent(
            URL(fileURLWithPath: appPath).lastPathComponent, isDirectory: true
        )
        try fileManager.createDirectory(at: appDestination, withIntermediateDirectories: true)

        do {
            for entry in archive where entry.path.hasPrefix(appPath) {
                let relativePath = String(entry.path.dropFirst(appPath.count))
                guard !relativePath.isEmpty else { continue }
                let components = relativePath.split(separator: "/")
                guard !components.contains(".."),
                      !relativePath.hasPrefix("/") else {
                    throw InstallError.unsafeArchivePath(entry.path)
                }

                let outputURL = appDestination.appendingPathComponent(relativePath)
                    .standardizedFileURL
                let basePath = appDestination.standardizedFileURL.path + "/"
                guard outputURL.path.hasPrefix(basePath) else {
                    throw InstallError.unsafeArchivePath(entry.path)
                }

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

            let installedInfo = appDestination.appendingPathComponent("Info.plist")
            guard fileManager.fileExists(atPath: installedInfo.path) else {
                throw InstallError.invalidInfoPlist
            }
            let displayName = (info["CFBundleDisplayName"] as? String)
                ?? (info["CFBundleName"] as? String)
                ?? bundleID
            return Installation(
                appURL: appDestination,
                bundleIdentifier: bundleID,
                displayName: displayName
            )
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }
}
