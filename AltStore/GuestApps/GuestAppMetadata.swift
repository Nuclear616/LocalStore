import Foundation
import UIKit
import ZIPFoundation

struct GuestAppMetadata {
    let displayName: String
    let bundleIdentifier: String?
    let icon: UIImage?

    static func read(from ipaURL: URL) -> GuestAppMetadata {
        let fallbackName = ipaURL.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: #"-[A-Fa-f0-9]{8}$"#, with: "", options: .regularExpression)

        do {
            guard let archive = Archive(url: ipaURL, accessMode: .read) else {
                return GuestAppMetadata(displayName: fallbackName, bundleIdentifier: nil, icon: nil)
            }
            guard let infoEntry = archive.first(where: {
                $0.path.hasPrefix("Payload/") && $0.path.hasSuffix(".app/Info.plist")
            }) else {
                return GuestAppMetadata(displayName: fallbackName, bundleIdentifier: nil, icon: nil)
            }

            var plistData = Data()
            _ = try archive.extract(infoEntry) { data in plistData.append(data) }
            guard let info = try PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
                return GuestAppMetadata(displayName: fallbackName, bundleIdentifier: nil, icon: nil)
            }

            let displayName = (info["CFBundleDisplayName"] as? String)
                ?? (info["CFBundleName"] as? String)
                ?? fallbackName
            let bundleIdentifier = info["CFBundleIdentifier"] as? String
            let appPath = String(infoEntry.path.dropLast("Info.plist".count))

            var iconNames: [String] = []
            if let icons = info["CFBundleIcons"] as? [String: Any],
               let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
               let files = primary["CFBundleIconFiles"] as? [String] {
                iconNames.append(contentsOf: files.reversed())
            }
            if let files = info["CFBundleIconFiles"] as? [String] {
                iconNames.append(contentsOf: files.reversed())
            }

            let entries = archive.filter {
                $0.path.hasPrefix(appPath) && $0.path.lowercased().hasSuffix(".png")
                    && iconRank(URL(fileURLWithPath: $0.path).lastPathComponent, preferredNames: iconNames) > 0
            }.sorted { lhs, rhs in
                iconRank(URL(fileURLWithPath: lhs.path).lastPathComponent, preferredNames: iconNames)
                    > iconRank(URL(fileURLWithPath: rhs.path).lastPathComponent, preferredNames: iconNames)
            }

            var appIcon: UIImage?
            for entry in entries {
                var imageData = Data()
                _ = try archive.extract(entry) { data in imageData.append(data) }
                if let image = UIImage(data: imageData) {
                    appIcon = image
                    break
                }
            }
            return GuestAppMetadata(displayName: displayName, bundleIdentifier: bundleIdentifier, icon: appIcon)
        } catch {
            debugLog("[ContainerApps] Could not read IPA metadata at \\(ipaURL.lastPathComponent): \\(error)")
            return GuestAppMetadata(displayName: fallbackName, bundleIdentifier: nil, icon: nil)
        }
    }

    private static func iconRank(_ fileName: String, preferredNames: [String]) -> Int {
        let stem = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        if let index = preferredNames.firstIndex(where: { stem == $0 || stem.hasPrefix($0 + "@") }) {
            return 10_000 - index * 100 + (stem.contains("@3x") ? 30 : stem.contains("@2x") ? 20 : 10)
        }
        if stem.localizedCaseInsensitiveContains("AppIcon") {
            return 5_000 + (stem.contains("@3x") ? 30 : stem.contains("@2x") ? 20 : 10)
        }
        return 0
    }
}

struct GuestAppRecord {
    let url: URL
    let metadata: GuestAppMetadata
}
