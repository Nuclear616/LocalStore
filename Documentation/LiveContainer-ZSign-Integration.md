# LiveContainer ZSign integration

## Scope

This change adds the first isolated signing component for the planned LiveContainer-style guest-app runtime. It does **not** make LocalStore a guest-app runner yet, and it does not replace SideSign / `ALTSigner` for ordinary app installation, refresh, or resign operations.

The implementation reference is LiveContainer **3.7.0**, pinned to commit `13a4da60dc9d7aa84ceb8d5479a2248ba05a0def`. That tag contains the ZSign dynamic-library target and Objective-C bridge (`ZSign/zsigner.h`, `ZSign/zsigner.m`, and `ZSign/zsign.mm`). LiveContainer's newer `main` branch has since moved to a different signer implementation, so this integration deliberately pins the version that still contains the requested ZSign code.

## Build and packaging

The IPA workflow checks out the pinned LiveContainer source with its submodules, builds the `ZSign` iOS dynamic-library target, and embeds `ZSign.dylib` plus its OpenSSL framework dependency in `LocalStore.app/Frameworks`.

The Swift bridge in `AltStore/GuestApps/Signing/LiveContainerZSign.swift` loads `ZSign.dylib` with `dlopen` and resolves the exported C function `zsign`. Its lower-level API accepts an extracted guest `.app` directory, provisioning-profile bytes, PKCS#12 bytes, and the PKCS#12 password. A second entry point obtains the active PKCS#12 identity from `CertificateManager`, reads LocalStore's embedded provisioning profile, checks that the profile is current and contains the active certificate, and only then starts signing. The result is reported through an observable `Progress` and completion callback.

## Safety and signing boundaries

- Existing SideSign installation and refresh code remains the source of truth for normal installed apps.
- ZSign is intended only for guest bundles once the LiveContainer loader exists.
- The caller must supply a provisioning profile and a matching certificate/private key.
- ZSign cannot grant entitlements that Apple's provisioning profile does not authorize, create a missing Apple capability, or bypass the device's provisioning restrictions.
- The guest runtime still needs the LiveContainer loader pieces (Mach-O preparation, `LiveProcess`/host execution path, dyld path handling, and `TweakLoader`) before an IPA can actually run inside LocalStore.
- A successful IPA build only verifies that the signer library is packaged. It does not prove signing or guest execution works on a device.

## Licensing

LiveContainer is licensed under AGPL-3.0. The ZSign sources and their required notices remain available from the pinned upstream source. The OpenSSL framework is obtained through LiveContainer's declared OpenSSL submodule; retain its upstream license notices in any redistributed build.
