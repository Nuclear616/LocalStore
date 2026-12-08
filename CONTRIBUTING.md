# Contributing to LocalStore

Thank you for your interest in contributing to LocalStore! LocalStore is a community-driven project focused on bringing the essential tools and functionality for iOS app sideloading together in one app. Contributions help improve its reliability, usability, compatibility, and documentation.

By contributing to this project, you agree to the Developer's Certificate of Origin in [CERTIFICATE-OF-ORIGIN.md](CERTIFICATE-OF-ORIGIN.md). Contributions are subject to that policy.

## Ways to contribute

There are many ways to help, even if you are not a developer:

- Write or improve documentation.
- Submit detailed bug reports and feature suggestions through [LocalStore Issues](https://github.com/Nuclear616/LocalStore/issues).
- Help test builds and report device or iOS-version compatibility issues.
- Help other users with setup and troubleshooting.
- Contribute code, reviews, and fixes through pull requests.

LocalStore builds on the work of SideStore, AltStore, and other open-source projects. Please preserve applicable license notices, attribution, and upstream compatibility when contributing.

## Development requirements

This guide assumes you:

- Are using a Mac.
- Have Xcode installed.
- Have basic command-line knowledge (running commands and navigating directories).
- Have basic Git knowledge. [GitHub Desktop](https://desktop.github.com) can simplify common Git tasks.
- Have basic Swift and iOS development knowledge.

## Setup

1. Fork the [LocalStore repository](https://github.com/Nuclear616/LocalStore) on GitHub.
2. Clone your fork, including its submodules:

   `git clone https://github.com/<your-github-username>/LocalStore.git --recurse-submodules`

   If you use GitHub Desktop, see [GitHub's cloning and forking guide](https://docs.github.com/en/desktop/contributing-and-collaborating-using-github-desktop/adding-and-cloning-repositories-from-github-desktop).

3. Copy `CodeSigning.xcconfig.sample` to `CodeSigning.xcconfig` and fill in the values required for your development setup.
4. **Development only:** Set `ALTDeviceID` in the relevant Info.plist to your device's UDID when running directly through Xcode. The normal installation flow may populate this value for you; a local development build may require it to be set manually for app resigning and installation to work correctly.
5. Open `AltStore.xcodeproj` in Xcode. The project file and some internal target or directory names retain upstream naming, so do not rename those paths without updating the build configuration and scripts that reference them.

Make and test your changes, then commit and push them to your fork and open a pull request against LocalStore.

## Prebuilt binaries

The upstream `minimuxer` and `em_proxy` components use prebuilt static-library binaries produced by GitHub Actions. This can speed up local builds and may avoid requiring Rust for routine app development.

The repository's `SideStore/fetch-prebuilt.sh` script checks whether downloaded binaries are current. It is run as part of the Xcode build process and checks for updates periodically. To force an update check, run:

```sh
bash ./SideStore/fetch-prebuilt.sh force
```

These paths and component names are retained from the upstream codebase.

## Building with Xcode

Install CocoaPods if it is required by your environment:

```sh
brew install cocoapods
pod install
```

Run `pod install` from the repository root, then build the project in Xcode as usual.

## Building an IPA for distribution

Install dependencies and generate the CocoaPods workspace if needed:

```sh
brew install cocoapods
pod install
```

The repository's Makefile currently provides the following IPA build commands:

```sh
# Stable release
make build fakesign ipa

# Stable debug
export BUILD_CONFIG=Debug
make build fakesign ipa

# Alpha release
export IS_ALPHA=1
make build fakesign ipa

# Alpha debug
export IS_ALPHA=1
export BUILD_CONFIG=Debug
make build fakesign ipa

# Beta release
export IS_BETA=1
make build fakesign ipa

# Beta debug
export IS_BETA=1
export BUILD_CONFIG=Debug
make build fakesign ipa
```

The default build configuration is `Release`. The current packaging scripts produce an IPA named `SideStore.ipa`; this is an internal upstream-derived artifact name and does not change the LocalStore branding shown in the app.

### Bundle identifier

The default bundle identifier remains the upstream `com.SideStore.SideStore` for compatibility with the current project configuration. For command-line builds, the `BUNDLE_ID_SUFFIX` environment variable can be used to add a suffix:

```sh
export BUNDLE_ID_SUFFIX=XYZ0123456
make build fakesign ipa
```

For a debug build:

```sh
export BUNDLE_ID_SUFFIX=XYZ0123456
export BUILD_CONFIG=Debug
make build fakesign ipa
```

When building through Xcode, `BUNDLE_ID_SUFFIX` is set by default using `DEVELOPMENT_TEAM`. You can customize or remove it by overriding the setting in your local `CodeSigning.xcconfig`, based on `CodeSigning.xcconfig.sample`.

> **Build privacy warning**
>
> Locally built binaries may contain paths from Xcode's DerivedData directory and, if you built minimuxer on your machine, paths under `$HOME/.cargo`. Those paths can include your local username. If you want to avoid including local machine paths, consider using the repository's GitHub Actions build instead.

## Developing minimuxer

For instructions on developing minimuxer itself, see the [minimuxer README](https://github.com/jkcoxson/minimuxer).

## Upstream references

LocalStore incorporates and adapts upstream SideStore and AltStore code and supporting projects. When changing upstream-derived functionality, consult the relevant upstream documentation and preserve their license and attribution requirements.
