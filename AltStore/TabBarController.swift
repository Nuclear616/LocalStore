//
//  TabBarController.swift
//  LocalStore
//

@preconcurrency import UIKit

final class TabBarController: UITabBarController
{
    private enum StoryboardTab: Int
    {
        case news = 0
        case sources = 1
        case browse = 2
        case myApps = 3
        case settings = 4
    }

    private var initialSegue: (identifier: String, sender: Any?)?
    private var _viewDidAppear = false
    private var sourcesViewController: SourcesViewController?
    private var settingsNavigationController: UINavigationController?

    required init?(coder aDecoder: NSCoder)
    {
        super.init(coder: aDecoder)

        NotificationCenter.default.addObserver(self, selector: #selector(importApp(_:)), name: AppDelegate.importAppDeepLinkNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(presentSources(_:)), name: AppDelegate.addSourceDeepLinkNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(openErrorLog(_:)), name: ToastView.openErrorLogNotification, object: nil)
    }

    override func viewDidLoad()
    {
        super.viewDidLoad()
        debugLog("[TabBarController] viewDidLoad()")

        guard let storyboardControllers = self.viewControllers,
              storyboardControllers.count > StoryboardTab.settings.rawValue,
              let myAppsNavigationController = storyboardControllers[StoryboardTab.myApps.rawValue] as? UINavigationController,
              let browseNavigationController = storyboardControllers[StoryboardTab.browse.rawValue] as? UINavigationController,
              let sourcesNavigationController = storyboardControllers[StoryboardTab.sources.rawValue] as? UINavigationController,
              let settingsNavigationController = storyboardControllers[StoryboardTab.settings.rawValue] as? UINavigationController
        else {
            debugLog("[TabBarController] Could not configure the three primary tabs from the storyboard.")
            return
        }

        self.settingsNavigationController = settingsNavigationController
        self.settingsNavigationController?.modalPresentationStyle = .formSheet

        self.overrideUserInterfaceStyle = .dark
        self.view.backgroundColor = .altBackground

        let navigationAppearance = UINavigationBarAppearance()
        navigationAppearance.configureWithOpaqueBackground()
        navigationAppearance.backgroundColor = .settingsBackground
        navigationAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        navigationAppearance.shadowColor = UIColor.altPrimary.withAlphaComponent(0.22)

        for navigationController in [myAppsNavigationController, browseNavigationController, sourcesNavigationController] {
            let bar = navigationController.navigationBar
            bar.standardAppearance = navigationAppearance
            bar.scrollEdgeAppearance = navigationAppearance
            bar.compactAppearance = navigationAppearance
            bar.tintColor = .altPrimary
            bar.barStyle = .black
            navigationController.view.backgroundColor = .altBackground
            navigationController.viewControllers.first?.view.backgroundColor = .altBackground
        }

        myAppsNavigationController.tabBarItem = UITabBarItem(title: "My Apps", image: UIImage(systemName: "square.grid.2x2"), selectedImage: UIImage(systemName: "square.grid.2x2.fill"))
        browseNavigationController.tabBarItem = UITabBarItem(title: "Browse", image: UIImage(systemName: "safari"), selectedImage: UIImage(systemName: "safari.fill"))
        sourcesNavigationController.tabBarItem = UITabBarItem(title: "Sources", image: UIImage(systemName: "square.stack.3d.up"), selectedImage: UIImage(systemName: "square.stack.3d.up.fill"))

        self.viewControllers = [myAppsNavigationController, browseNavigationController, sourcesNavigationController]
        self.sourcesViewController = sourcesNavigationController.viewControllers.first as? SourcesViewController

        for navigationController in [myAppsNavigationController, browseNavigationController, sourcesNavigationController] {
            guard let rootViewController = navigationController.viewControllers.first else { continue }
            self.installAccountButton(on: rootViewController)
        }

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = .settingsBackground
        tabAppearance.shadowColor = UIColor.altPrimary.withAlphaComponent(0.22)

        for itemAppearance in [
            tabAppearance.stackedLayoutAppearance,
            tabAppearance.inlineLayoutAppearance,
            tabAppearance.compactInlineLayoutAppearance
        ] {
            itemAppearance.normal.iconColor = .secondaryLabel
            itemAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.secondaryLabel]
            itemAppearance.selected.iconColor = .altPrimary
            itemAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor.altPrimary]
        }

        self.tabBar.standardAppearance = tabAppearance
        self.tabBar.scrollEdgeAppearance = tabAppearance
        self.tabBar.tintColor = .altPrimary
        self.tabBar.unselectedItemTintColor = .secondaryLabel
    }

    override func viewDidAppear(_ animated: Bool)
    {
        super.viewDidAppear(animated)
        debugLog("[TabBarController] viewDidAppear() — TabBarController is now visible")

        _viewDidAppear = true

        if let (identifier, sender) = self.initialSegue {
            self.initialSegue = nil
            self.performSegue(withIdentifier: identifier, sender: sender)
        }
    }

    override func performSegue(withIdentifier identifier: String, sender: Any?)
    {
        guard _viewDidAppear else {
            self.initialSegue = (identifier, sender)
            return
        }

        super.performSegue(withIdentifier: identifier, sender: sender)
    }

    private func installAccountButton(on viewController: UIViewController)
    {
        let button = UIBarButtonItem(image: UIImage(systemName: "person.crop.circle"), menu: self.makeAccountMenu())
        button.accessibilityLabel = "Account and Settings"
        viewController.navigationItem.rightBarButtonItems = [button] + (viewController.navigationItem.rightBarButtonItems ?? [])
    }

    private func makeAccountMenu() -> UIMenu
    {
        var actions: [UIMenuElement] = []

        if !AuthManager.shared.isAuthenticated {
            actions.append(UIAction(title: "Sign In", image: UIImage(systemName: "person.crop.circle.badge.plus")) { [weak self] _ in
                self?.presentSettings(startSignIn: true)
            })
        } else {
            actions.append(UIAction(title: "Account", image: UIImage(systemName: "person.crop.circle")) { [weak self] _ in
                self?.presentSettings(startSignIn: false)
            })
        }

        actions.append(UIAction(title: "Settings", image: UIImage(systemName: "gearshape")) { [weak self] _ in
            self?.presentSettings(startSignIn: false)
        })

        return UIMenu(title: "LocalStore", children: actions)
    }

    private func presentSettings(startSignIn: Bool)
    {
        guard let settingsNavigationController,
              let settingsViewController = settingsNavigationController.viewControllers.first as? SettingsViewController
        else {
            debugLog("[TabBarController] Settings navigation controller is unavailable.")
            return
        }

        if self.presentedViewController === settingsNavigationController { return }

        settingsNavigationController.popToRootViewController(animated: false)
        settingsViewController.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) }
        )

        self.present(settingsNavigationController, animated: true) {
            if startSignIn {
                settingsViewController.startSignInFromAccountMenu()
            }
        }
    }
}

extension TabBarController
{
    @objc func presentSources(_ sender: Any)
    {
        if let presentedViewController = self.presentedViewController {
            presentedViewController.dismiss(animated: true) {
                self.presentSources(sender)
            }
            return
        }

        if let notification = sender as? Notification,
           let sourceURL = notification.userInfo?[AppDelegate.addSourceDeepLinkURLKey] as? URL {
            self.sourcesViewController?.deepLinkSourceURL = sourceURL
        }

        self.selectedIndex = 2
    }

    @objc private func importApp(_ notification: Notification)
    {
        self.selectedIndex = 0
    }

    @objc private func openErrorLog(_ notification: Notification)
    {
        self.presentSettings(startSignIn: false)
    }
}
