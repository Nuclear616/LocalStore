//
//  TabBarController.swift
//  LocalStore
//

@preconcurrency import UIKit
import UniformTypeIdentifiers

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

        let containerAppsViewController = ContainerAppsViewController(style: .insetGrouped)
        containerAppsViewController.title = "Container Apps"
        let containerAppsNavigationController = UINavigationController(rootViewController: containerAppsViewController)
        containerAppsNavigationController.navigationBar.standardAppearance = navigationAppearance
        containerAppsNavigationController.navigationBar.scrollEdgeAppearance = navigationAppearance
        containerAppsNavigationController.navigationBar.compactAppearance = navigationAppearance
        containerAppsNavigationController.navigationBar.tintColor = .altPrimary
        containerAppsNavigationController.navigationBar.barStyle = .black
        containerAppsNavigationController.view.backgroundColor = .altBackground

        containerAppsNavigationController.tabBarItem = UITabBarItem(
            title: "Container Apps",
            image: UIImage(systemName: "shippingbox"),
            selectedImage: UIImage(systemName: "shippingbox.fill")
        )
        self.viewControllers = [containerAppsNavigationController, myAppsNavigationController, browseNavigationController, sourcesNavigationController]
        self.sourcesViewController = sourcesNavigationController.viewControllers.first as? SourcesViewController

        for navigationController in [containerAppsNavigationController, myAppsNavigationController, browseNavigationController, sourcesNavigationController] {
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

        self.selectedIndex = 3
    }

    @objc private func importApp(_ notification: Notification)
    {
        self.selectedIndex = 1
    }

    @objc private func openErrorLog(_ notification: Notification)
    {
        self.presentSettings(startSignIn: false)
    }
}


/// A first-class library for IPAs staged for the LiveContainer-style guest runtime.
/// The guest loader is deliberately not simulated here: launching remains unavailable
/// until LiveProcess and TweakLoader are integrated and verified in the host process.
final class ContainerAppsViewController: UITableViewController, UIDocumentPickerDelegate {
    private var guestAppsDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support.appendingPathComponent("LocalStore/GuestApps", isDirectory: true)
    }

    private var apps: [GuestAppRecord] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .altBackground
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "ContainerAppCell")
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(importIPA)
        )
        refreshApps()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshApps()
    }

    private func refreshApps() {
        do {
            try FileManager.default.createDirectory(at: guestAppsDirectory, withIntermediateDirectories: true)
            let urls = try FileManager.default.contentsOfDirectory(
                at: guestAppsDirectory,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ).filter { $0.pathExtension.lowercased() == "ipa" }
             .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            apps = urls.map { GuestAppRecord(url: $0, metadata: GuestAppMetadata.read(from: $0)) }
            tableView.reloadData()
        } catch {
            debugLog("[ContainerApps] Could not load guest IPA library: \\(error)")
        }
    }

    @objc private func importIPA() {
        let ipaType = UTType(filenameExtension: "ipa") ?? .data
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [ipaType], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = true
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        do {
            try FileManager.default.createDirectory(at: guestAppsDirectory, withIntermediateDirectories: true)
            for sourceURL in urls {
                let hasAccess = sourceURL.startAccessingSecurityScopedResource()
                defer { if hasAccess { sourceURL.stopAccessingSecurityScopedResource() } }
                guard sourceURL.pathExtension.lowercased() == "ipa" else { continue }
                let base = sourceURL.deletingPathExtension().lastPathComponent
                    .replacingOccurrences(of: "/", with: "-")
                let destination = guestAppsDirectory.appendingPathComponent(
                    "\\(base)-\\(UUID().uuidString.prefix(8)).ipa"
                )
                try FileManager.default.copyItem(at: sourceURL, to: destination)
            }
            refreshApps()
        } catch {
            let alert = UIAlertController(title: "Import Failed", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return apps.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ContainerAppCell", for: indexPath)
        var content = cell.defaultContentConfiguration()
        let app = apps[indexPath.row]
        content.image = app.metadata.icon ?? UIImage(systemName: "app.dashed")
        content.imageProperties.tintColor = .altPrimary
        content.imageProperties.maximumSize = CGSize(width: 44, height: 44)
        content.text = app.metadata.displayName
        content.secondaryText = app.metadata.bundleIdentifier ?? "Guest IPA"
        cell.contentConfiguration = content
        cell.backgroundColor = .secondarySystemGroupedBackground
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let app = apps[indexPath.row]
        do {
            let installation = try GuestAppInstaller().prepare(from: app.url)
            UserDefaults.standard.set(installation.launchIdentifier, forKey: "selected")
            UserDefaults.standard.set(installation.containerIdentifier, forKey: "selectedContainer")

            let alert = UIAlertController(
                title: "Launch \(installation.displayName)?",
                message: "The LiveContainer guest bootstrap is staged. LocalStore must close and be reopened so the bootstrap can take over the process before the normal LocalStore interface starts.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Not Now", style: .cancel) { _ in
                UserDefaults.standard.removeObject(forKey: "selected")
                UserDefaults.standard.removeObject(forKey: "selectedContainer")
            })
            alert.addAction(UIAlertAction(title: "Close LocalStore", style: .default) { _ in
                // Persist the bootstrap handoff before terminating. UserDefaults may
                // otherwise still have pending writes when exit(0) ends the process.
                UserDefaults.standard.synchronize()
                exit(0)
            })
            present(alert, animated: true)
        } catch {
            let alert = UIAlertController(
                title: "Guest Preparation Failed",
                message: error.localizedDescription,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, completion in
            guard let self else { completion(false); return }
            do {
                try FileManager.default.removeItem(at: self.apps[indexPath.row].url)
                self.refreshApps()
                completion(true)
            } catch {
                completion(false)
            }
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return apps.isEmpty ? nil : "Imported Apps"
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return apps.isEmpty
            ? "Tap + to add an IPA. App names and icons are read from each IPA automatically."
            : "Container Apps are stored separately and do not consume a normal SpringBoard installation slot."
    }
}
