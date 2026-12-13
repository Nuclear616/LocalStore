import UIKit
import Foundation
import Darwin

// LiveContainer's bootstrap must run before UIApplicationMain. It replaces
// the host bundle/executable environment and transfers control to the guest
// executable. Calling it from a view-controller tap handler is not safe.
if UserDefaults.standard.string(forKey: "selected") != nil {
    let frameworkURL = Bundle.main.bundleURL
        .appendingPathComponent("Frameworks/LiveContainerShared.framework/LiveContainerShared")
    guard let handle = dlopen(frameworkURL.path, RTLD_NOW | RTLD_GLOBAL) else {
        let message = dlerror().map { String(cString: $0) } ?? "unknown error"
        NSLog("[LocalStore GuestRuntime] Could not load LiveContainerShared: %@", message)
        UserDefaults.standard.removeObject(forKey: "selected")
        UserDefaults.standard.removeObject(forKey: "selectedContainer")
        exit(78)
    }
    guard let symbol = dlsym(handle, "LiveContainerMain") else {
        let message = dlerror().map { String(cString: $0) } ?? "unknown error"
        NSLog("[LocalStore GuestRuntime] LiveContainerMain export missing: %@", message)
        UserDefaults.standard.removeObject(forKey: "selected")
        UserDefaults.standard.removeObject(forKey: "selectedContainer")
        exit(79)
    }
    typealias Bootstrap = @convention(c) (
        Int32,
        UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
    ) -> Int32
    let bootstrap = unsafeBitCast(symbol, to: Bootstrap.self)
    let result = bootstrap(CommandLine.argc, CommandLine.unsafeArgv)
    // A guest returning normally is unusual; do not enter LocalStore with the
    // process bundle/environment already rewritten by the guest bootstrap.
    exit(result == 0 ? 0 : Int32(result))
}

UIApplicationMain(
    CommandLine.argc,
    CommandLine.unsafeArgv,
    nil,
    NSStringFromClass(AppDelegate.self)
)
