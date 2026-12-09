# LocalStore

LocalStore is an iOS app for installing, signing, and refreshing apps on-device using an Apple ID.

It is a community-maintained sideloading app built on the foundations of the open-source iOS sideloading ecosystem. LocalStore keeps the familiar app-management workflow while developing its own identity, configuration, and additional device-side features.

## Features

- Install and manage sideloaded apps.
- Sign apps with an Apple ID and a personal development certificate.
- Refresh installed apps to help keep their signing period from expiring.
- Import IPA files and manage app signing.
- Configure pairing, network discovery, and developer services.
- Experimental built-in connectivity and JIT-related integrations are under active development.

## Supported iOS versions

- **Minimum supported version: iOS 17.4**
- **Supported: iOS 17.4 and later**
- iOS 17.0–17.3 and all iOS 16 versions are not supported.
- Compatibility with future iOS releases depends on the APIs and dependencies used by each build.

The deployment target is set to iOS 17.4 across the app's Xcode targets. A successful build does not guarantee every feature has been device-tested on every supported iOS release.

## Requirements

- iOS 17.4 or later.
- An Apple ID for signing.
- A valid pairing configuration for features that require device communication.

## Building

The project is built with the GitHub Actions workflow:

[LocalStore IPA Build](https://github.com/Nuclear616/LocalStore/actions/workflows/localstore-ipa.yml)

Builds and artifacts are available from the repository's Actions page.

## Upstream acknowledgements

LocalStore incorporates and adapts open-source work from the [original sideloading project](https://github.com/SideStore/SideStore), [AltStore](https://github.com/rileytestut/AltStore), and their respective contributors. Their upstream licenses and copyright notices remain applicable to the portions of code they cover.

## License

This project is licensed under the GNU Affero General Public License v3.0. See [LICENSE](./LICENSE) for details.
