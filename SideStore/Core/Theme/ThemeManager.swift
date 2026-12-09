//
//  ThemeManager.swift
//  SideStore
//
//  Created by Magesh K on 9/8/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import UIKit
import Combine

public struct ThemePreset: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let hex: String

    public var color: UIColor {
        UIColor(hex: hex) ?? .defaultAltPrimary
    }

    public static let presets: [ThemePreset] = [
        ThemePreset(id: "classic", name: "LocalStore Crimson", hex: "#F20D2F"),
        ThemePreset(id: "neonViolet", name: "Crimson Glow", hex: "#FF334F"),
        ThemePreset(id: "sunsetCrimson", name: "Deep Scarlet", hex: "#B90025"),
        ThemePreset(id: "sapphireBlue", name: "Sapphire Blue", hex: "#3B82F6"),
        ThemePreset(id: "cyberpunkGold", name: "Cyberpunk Gold", hex: "#F59E0B"),
        ThemePreset(id: "emeraldMint", name: "Emerald Mint", hex: "#10B981"),
        ThemePreset(id: "electricPink", name: "Electric Pink", hex: "#EC4899")
    ]
}

public final class ThemeManager: ObservableObject {
    public static let shared = ThemeManager()
    public static let themeDidChangeNotification = Notification.Name("SideStoreThemeDidChangeNotification")

    private static let userDefaultsKey = "userCustomThemeHex"
    private static let liquidGlassUserDefaultsKey = "localStoreLiquidGlassEnabled"
    private static let opaqueBarColor = UIColor(red: 0.035, green: 0.035, blue: 0.045, alpha: 1)

    @Published public var isLiquidGlassEnabled: Bool = UserDefaults.standard.object(forKey: "localStoreLiquidGlassEnabled") as? Bool ?? false {
        didSet {
            UserDefaults.standard.set(isLiquidGlassEnabled, forKey: Self.liquidGlassUserDefaultsKey)
            Self.applySystemBarAppearance(liquidGlassEnabled: isLiquidGlassEnabled)
            NotificationCenter.default.post(name: Self.themeDidChangeNotification, object: nil)
        }
    }

    @Published public var primaryColor: UIColor {
        didSet {
            UserDefaults.standard.set(primaryColor.hexString, forKey: Self.userDefaultsKey)
            NotificationCenter.default.post(name: Self.themeDidChangeNotification, object: primaryColor)
            DispatchQueue.main.async {
                if let window = UIApplication.alt_shared?.alt_keyWindow {
                    window.tintColor = self.primaryColor
                }
            }
        }
    }

    private init() {
        if let hex = UserDefaults.standard.string(forKey: Self.userDefaultsKey),
           let color = UIColor(hex: hex) {
            self.primaryColor = color
        } else {
            self.primaryColor = .defaultAltPrimary
        }
        Self.applySystemBarAppearance(liquidGlassEnabled: self.isLiquidGlassEnabled)
    }

    /// Builds the navigation appearance for the selected Liquid Glass style.
    public func navigationBarAppearance() -> UINavigationBarAppearance {
        Self.makeNavigationBarAppearance(liquidGlassEnabled: isLiquidGlassEnabled)
    }

    /// Applies the selected style to a navigation item that overrides UIAppearance.
    public func applyNavigationAppearance(to navigationItem: UINavigationItem) {
        let appearance = navigationBarAppearance()
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactAppearance = appearance
    }

    private static func makeNavigationBarAppearance(liquidGlassEnabled: Bool) -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        if liquidGlassEnabled {
            appearance.configureWithDefaultBackground()
        } else {
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = opaqueBarColor
            appearance.shadowColor = .clear
        }
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        return appearance
    }

    /// Updates both UIAppearance defaults and already-created bars. Updating only
    /// UIAppearance leaves the visible navigation/tab bars unchanged until recreated.
    private static func applySystemBarAppearance(liquidGlassEnabled: Bool) {
        let navigationAppearance = makeNavigationBarAppearance(liquidGlassEnabled: liquidGlassEnabled)
        let tabAppearance = UITabBarAppearance()

        if liquidGlassEnabled {
            tabAppearance.configureWithDefaultBackground()
        } else {
            tabAppearance.configureWithOpaqueBackground()
            tabAppearance.backgroundColor = opaqueBarColor
            tabAppearance.shadowColor = .clear
        }

        UINavigationBar.appearance().isTranslucent = liquidGlassEnabled
        UITabBar.appearance().isTranslucent = liquidGlassEnabled
        UINavigationBar.appearance().standardAppearance = navigationAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navigationAppearance
        UINavigationBar.appearance().compactAppearance = navigationAppearance
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let updateVisibleBars = {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            for window in scenes.flatMap(\.windows) where !window.isHidden {
                Self.applyAppearance(
                    in: window.rootViewController,
                    navigationAppearance: navigationAppearance,
                    tabAppearance: tabAppearance,
                    liquidGlassEnabled: liquidGlassEnabled
                )
            }
        }

        if Thread.isMainThread {
            updateVisibleBars()
        } else {
            DispatchQueue.main.async(execute: updateVisibleBars)
        }
    }

    private static func applyAppearance(
        in viewController: UIViewController?,
        navigationAppearance: UINavigationBarAppearance,
        tabAppearance: UITabBarAppearance,
        liquidGlassEnabled: Bool
    ) {
        guard let viewController else { return }

        if let navigationController = viewController as? UINavigationController {
            let bar = navigationController.navigationBar
            bar.isTranslucent = liquidGlassEnabled
            bar.standardAppearance = navigationAppearance
            bar.scrollEdgeAppearance = navigationAppearance
            bar.compactAppearance = navigationAppearance
            for child in navigationController.viewControllers {
                child.navigationItem.standardAppearance = navigationAppearance
                child.navigationItem.scrollEdgeAppearance = navigationAppearance
                child.navigationItem.compactAppearance = navigationAppearance
                applyAppearance(
                    in: child,
                    navigationAppearance: navigationAppearance,
                    tabAppearance: tabAppearance,
                    liquidGlassEnabled: liquidGlassEnabled
                )
            }
        }

        if let tabController = viewController as? UITabBarController {
            let bar = tabController.tabBar
            bar.isTranslucent = liquidGlassEnabled
            bar.standardAppearance = tabAppearance
            bar.scrollEdgeAppearance = tabAppearance
            for child in tabController.viewControllers ?? [] {
                applyAppearance(
                    in: child,
                    navigationAppearance: navigationAppearance,
                    tabAppearance: tabAppearance,
                    liquidGlassEnabled: liquidGlassEnabled
                )
            }
        }

        if let presented = viewController.presentedViewController {
            applyAppearance(
                in: presented,
                navigationAppearance: navigationAppearance,
                tabAppearance: tabAppearance,
                liquidGlassEnabled: liquidGlassEnabled
            )
        }
    }

    public func resetToDefault() {
        self.primaryColor = .defaultAltPrimary
        UserDefaults.standard.removeObject(forKey: Self.userDefaultsKey)
    }
}

public extension UIColor {
    convenience init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if hexSanitized.hasPrefix("#") {
            hexSanitized.remove(at: hexSanitized.startIndex)
        }

        var rgbValue: UInt64 = 0
        guard Scanner(string: hexSanitized).scanHexInt64(&rgbValue) else { return nil }

        let r, g, b, a: CGFloat
        if hexSanitized.count == 6 {
            r = CGFloat((rgbValue & 0xFF0000) >> 16) / 255.0
            g = CGFloat((rgbValue & 0x00FF00) >> 8) / 255.0
            b = CGFloat(rgbValue & 0x0000FF) / 255.0
            a = 1.0
        } else if hexSanitized.count == 8 {
            r = CGFloat((rgbValue & 0xFF000000) >> 24) / 255.0
            g = CGFloat((rgbValue & 0x00FF0000) >> 16) / 255.0
            b = CGFloat((rgbValue & 0x0000FF00) >> 8) / 255.0
            a = CGFloat(rgbValue & 0x000000FF) / 255.0
        } else {
            return nil
        }

        self.init(red: r, green: g, blue: b, alpha: a)
    }

    var rgbComponents: (r: Int, g: Int, b: Int) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Int(r * 255), Int(g * 255), Int(b * 255))
    }

    var hslComponents: (h: Int, s: Int, l: Int) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)

        let maxVal = max(r, max(g, b))
        let minVal = min(r, min(g, b))
        let delta = maxVal - minVal

        var h: CGFloat = 0
        var s: CGFloat = 0
        let l: CGFloat = (maxVal + minVal) / 2.0

        if delta != 0 {
            s = l > 0.5 ? delta / (2.0 - maxVal - minVal) : delta / (maxVal + minVal)

            if maxVal == r {
                h = (g - b) / delta + (g < b ? 6 : 0)
            } else if maxVal == g {
                h = (b - r) / delta + 2
            } else {
                h = (r - g) / delta + 4
            }
            h /= 6.0
        }

        return (Int(h * 360), Int(s * 100), Int(l * 100))
    }
}
