//
//  LiveContainerZSign.swift
//  LocalStore
//
//  Runtime bridge for the ZSign library used by LiveContainer 3.7.0.
//  ZSign is loaded dynamically so ordinary LocalStore signing remains unchanged.
//

import Foundation
import Darwin
import SideSign

enum LiveContainerZSignError: LocalizedError {
    case libraryMissing
    case libraryLoadFailed(String)
    case invalidInput(String)
    case missingActiveCertificate
    case hostProvisioningProfileMissing
    case expiredProvisioningProfile
    case activeCertificateNotInProfile

    var errorDescription: String? {
        switch self {
        case .libraryMissing:
            return "The bundled LiveContainer ZSign library is missing."
        case .libraryLoadFailed(let reason):
            return "Could not load LiveContainer ZSign: \(reason)"
        case .invalidInput(let reason):
            return reason
        case .missingActiveCertificate:
            return "LocalStore has no active PKCS#12 signing certificate."
        case .hostProvisioningProfileMissing:
            return "LocalStore's embedded provisioning profile could not be read."
        case .expiredProvisioningProfile:
            return "LocalStore's embedded provisioning profile has expired."
        case .activeCertificateNotInProfile:
            return "The active certificate is not included in LocalStore's embedded provisioning profile. Select the matching signing identity before using guest signing."
        }
    }
}

/// Optional signer for guest app bundles hosted by the future LiveContainer runtime.
/// This does not replace SideSign/ALTSigner for normal app installation or refresh.
enum LiveContainerZSign {
    private typealias SignFunction = @convention(c) (
        UnsafeRawPointer, UnsafeRawPointer, UnsafeRawPointer,
        UnsafeRawPointer, UnsafeRawPointer, UnsafeRawPointer
    ) -> Void

    private static let lock = NSLock()
    private static var libraryHandle: UnsafeMutableRawPointer?
    private static var cachedSignFunction: SignFunction?

    private static func signFunction() throws -> SignFunction {
        lock.lock()
        defer { lock.unlock() }
        if let cachedSignFunction { return cachedSignFunction }

        let libraryURL = Bundle.main.bundleURL
            .appendingPathComponent("Frameworks", isDirectory: true)
            .appendingPathComponent("ZSign.dylib")
        guard FileManager.default.fileExists(atPath: libraryURL.path) else {
            throw LiveContainerZSignError.libraryMissing
        }
        guard let handle = dlopen(libraryURL.path, RTLD_NOW | RTLD_GLOBAL) else {
            let reason = dlerror().map { String(cString: $0) } ?? "Unknown dynamic-loader error."
            throw LiveContainerZSignError.libraryLoadFailed(reason)
        }
        guard let symbol = dlsym(handle, "zsign") else {
            let reason = dlerror().map { String(cString: $0) } ?? "Symbol zsign was not found."
            dlclose(handle)
            throw LiveContainerZSignError.libraryLoadFailed(reason)
        }
        let function = unsafeBitCast(symbol, to: SignFunction.self)
        libraryHandle = handle
        cachedSignFunction = function
        return function
    }

    /// Signs supported Mach-O files in an extracted guest .app bundle.
    /// The caller must provide a provisioning profile and matching PKCS#12 identity.
    @discardableResult
    static func sign(
        appBundleAt appBundleURL: URL,
        provisioningProfile: Data,
        p12Data: Data,
        password: String,
        completionHandler: @escaping (Bool, NSError?) -> Void
    ) throws -> Progress {
        guard appBundleURL.isFileURL, FileManager.default.fileExists(atPath: appBundleURL.path) else {
            throw LiveContainerZSignError.invalidInput("The guest app bundle does not exist at the supplied path.")
        }
        guard !provisioningProfile.isEmpty else {
            throw LiveContainerZSignError.invalidInput("The provisioning profile data is empty.")
        }
        guard !p12Data.isEmpty else {
            throw LiveContainerZSignError.invalidInput("The PKCS#12 signing identity is empty.")
        }

        let function = try signFunction()
        let progress = Progress(totalUnitCount: 1_000)
        let appPathObject = appBundleURL.path as NSString
        let profileObject = provisioningProfile as NSData
        let keyObject = p12Data as NSData
        let passwordObject = password as NSString

        let callback: @convention(block) (Bool, NSError?) -> Void = { success, error in
            if success, error == nil {
                completionHandler(true, nil)
            } else {
                let failure = error ?? NSError(
                    domain: "LocalStore.LiveContainerZSign",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "ZSign could not sign every executable in the guest app."]
                )
                completionHandler(false, failure)
            }
        }

        let appPathPointer = Unmanaged.passUnretained(appPathObject).toOpaque()
        let profilePointer = Unmanaged.passUnretained(profileObject).toOpaque()
        let keyPointer = Unmanaged.passUnretained(keyObject).toOpaque()
        let passwordPointer = Unmanaged.passUnretained(passwordObject).toOpaque()
        let progressPointer = Unmanaged.passUnretained(progress).toOpaque()
        let callbackPointer = Unmanaged.passUnretained(callback as AnyObject).toOpaque()

        // ZSign's C entry point walks the bundle synchronously. Keep it off the UI thread.
        OperationQueue.global(qos: .userInitiated).addOperation {
            withExtendedLifetime((appPathObject, profileObject, keyObject, passwordObject, progress, callback)) {
                function(
                    UnsafeRawPointer(appPathPointer),
                    UnsafeRawPointer(profilePointer),
                    UnsafeRawPointer(keyPointer),
                    UnsafeRawPointer(passwordPointer),
                    UnsafeRawPointer(progressPointer),
                    UnsafeRawPointer(callbackPointer)
                )
            }
        }
        return progress
    }
    /// Uses LocalStore's own embedded profile and the active certificate already held by CertificateManager.
    /// This intentionally fails closed if the certificate is not one of the profile's DeveloperCertificates.
    @discardableResult
    static func signUsingLocalStoreIdentity(
        appBundleAt appBundleURL: URL,
        completionHandler: @escaping (Bool, NSError?) -> Void
    ) throws -> Progress {
        guard let active = CertificateManager.shared.activeCertificate else {
            throw LiveContainerZSignError.missingActiveCertificate
        }

        let profileURL = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let profileData = try? Data(contentsOf: profileURL) else {
            throw LiveContainerZSignError.hostProvisioningProfileMissing
        }

        let profile = try ProvisioningProfile(data: profileData)
        guard profile.expirationDate > Date() else {
            throw LiveContainerZSignError.expiredProvisioningProfile
        }
        guard let certificateData = active.certificate.x509.data,
              profile.certificates.contains(where: { $0.data == certificateData }) else {
            throw LiveContainerZSignError.activeCertificateNotInProfile
        }

        return try sign(
            appBundleAt: appBundleURL,
            provisioningProfile: profileData,
            p12Data: active.p12Data,
            password: active.password ?? "",
            completionHandler: completionHandler
        )
    }
}
