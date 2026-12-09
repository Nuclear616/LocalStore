# Contributing to LocalStore

Thank you for your interest in contributing to LocalStore! LocalStore is a community-maintained project, and it's made possible by people like you.

By contributing to this project (LocalStore), you agree to the Developer's Certificate of Origin found in [CERTIFICATE-OF-ORIGIN.md](CERTIFICATE-OF-ORIGIN.md). Any contributions to this project after the addition of the Developer's Certificate of Origin are subject to its policy.

There are many ways to contribute to LocalStore, so if you aren't a developer, there are still many other ways you can help out:

-   Writing documentation for LocalStore.
-   [Submitting detailed bug reports and suggesting new features](https://github.com/Nuclear616/LocalStore/issues/new/choose)
-   Helping out with support
    -   [LocalStore GitHub Discussions](https://github.com/Nuclear616/LocalStore/discussions)

However, this guide will focus on the development side of things. For now, we will only have setup information here, but you can [join our Discord](https://discord.gg/RgpFBX3Q3k) if you need help
after setup.

## Requirements

This guide assumes you:

-   are on a Mac
-   have Xcode installed
-   have basic command line knowledge (know how to run commands, cd into a directory)
-   have basic Git knowledge ([GitHub Desktop](https://desktop.github.com) is a great tool for beginners, and greatly simplifies working with Git)
-   have basic Swift/iOS development knowledge

## Setup

1. Fork the LocalStore repo on GitHub.
2. Clone the fork: `git clone https://github.com/<your github username>/LocalStore.git --recurse-submodules`

    If you are using GitHub Desktop, refer to
    [this guide](https://docs.github.com/en/desktop/contributing-and-collaborating-using-github-desktop/adding-and-cloning-repositories/cloning-and-forking-repositories-from-github-desktop).

3. Copy `CodeSigning.xcconfig.sample` to `CodeSigning.xcconfig` and fill in the values.
4. Finally, open `AltStore.xcodeproj` in Xcode. The project uses Swift Package Manager and Git submodules; cloning with `--recurse-submodules` initializes the submodules. Xcode resolves the Swift packages when the project is opened.

Next, make and test your changes. Then, commit and push your changes using git and make a pull request.

## Building with Xcode

1. Open `AltStore.xcodeproj`.
2. Select the `LocalStore` scheme and an iOS device or simulator destination.
3. If you need to sign a local development build, copy `CodeSigning.xcconfig.sample` to `CodeSigning.xcconfig` and set your Apple Developer Team ID and signing options. Do not commit your private signing configuration.
4. Build from Xcode. Swift packages are managed by the project; CocoaPods and `pod install` are not required.

## Building an IPA for distribution

The repository's Makefile can archive the app, apply the project's ad-hoc/fake-signing steps, and package the IPA:

```sh
make build fakesign ipa
```

The default configuration is `Release`. To build the Debug configuration:

```sh
BUILD_CONFIG=Debug make build fakesign ipa
```

The resulting package is `LocalStore.ipa` in the repository root. For CI builds, use the [LocalStore IPA Build workflow](https://github.com/Nuclear616/LocalStore/actions/workflows/localstore-ipa.yml); its artifact is the authoritative build output.

### Bundle identifiers

The default Release app bundle identifier is `com.nuclearcorez.SideStore`. Debug builds append the configured development Team ID, producing `com.nuclearcorez.SideStore.<DEVELOPMENT_TEAM>`. The helper extension uses `com.nuclearcorez.SideStore.StikJITHelper` in the CI release package.

The bundle identifier prefix is controlled by `ORG_IDENTIFIER` in `Build.xcconfig` (or an optional local `CodeSigning.xcconfig` override). The app's `SideStore` suffix is defined by the project configuration. `BUNDLE_ID_SUFFIX` is not a supported override and should not be used.

## Developing minimuxer alongside LocalStore

Please see [minimuxer's README](https://github.com/SideStore/minimuxer) for development instructions.
