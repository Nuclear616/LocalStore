# LocalStore

LocalStore is an iOS app for installing, signing, and refreshing apps on-device using an Apple ID.

It is a community-maintained sideloading app built on the foundations of the open-source iOS sideloading ecosystem. LocalStore keeps the familiar app-management workflow while developing its own identity, configuration, and additional device-side features.

## Features

- Install and manage sideloaded apps.
- Sign apps with an Apple ID and a personal development certificate.
- Refresh installed apps to help keep their signing period from expiring.
- Import IPA files and manage app signing.
- Configure RemotePairing, network discovery, and developer services. Legacy Lockdown pairing-file support is removed; LocalStore targets iOS 17.4 and later.
- StikJIT integration for JIT-related workflows.
- Experimental built-in packet-tunnel connectivity is under active development. The built-in tunnel should be considered experimental until it has been confirmed working on a device with the required Apple entitlements.

## Supported iOS versions

| iOS version | Support |
| --- | --- |
| **iOS 17.4 and later** | Minimum supported range; compatibility may vary by release |
| iOS 17.0–17.3 | Not supported |
| iOS 16 and earlier | Not supported |

**Minimum deployment target: iOS 17.4.** The LocalStore app and the built-in tunnel extension are configured for iOS 17.4 or later. Do not expect builds targeting this branch to install or run on iOS 17.0–17.3 or iOS 16.

A minimum deployment target does not guarantee that every feature works on every later iOS release. Newer iOS versions may introduce changes that require additional compatibility work.

## Requirements and notes

- An iPhone or iPad running iOS/iPadOS 17.4 or later.
- An Apple ID and a valid signing method to install and refresh apps.
- A valid RemotePairing record configured for features that communicate with a connected device. Legacy Lockdown pairing files are not supported.
- A network connection for signing, provisioning, and app installation tasks.
- JIT availability depends on the device, iOS version, RemotePairing state, and the JIT workflow being used.
- The built-in packet tunnel is experimental. Building an IPA with the tunnel extension embedded does **not** by itself mean iOS will authorize or activate it. Packet Tunnel use requires the appropriate Apple Network Extension entitlement and provisioning support for the signing identity.
- Until the built-in tunnel has been verified on-device, keep the existing LocalDevVPN workflow available as a fallback.

## Building

The project is built with the GitHub Actions workflow:

[LocalStore IPA Build](https://github.com/Nuclear616/LocalStore/actions/workflows/localstore-ipa.yml)

Builds and artifacts are available from the repository's Actions page. A successful workflow means the configured build and packaging checks passed; it does not replace testing the IPA on a physical device.

## Upstream acknowledgements

LocalStore incorporates and adapts open-source work from the [original sideloading project](https://github.com/SideStore/SideStore), [AltStore](https://github.com/rileytestut/AltStore), and their respective contributors. Their upstream licenses and copyright notices remain applicable to the portions of code they cover.

## License

This project is licensed under the GNU Affero General Public License v3.0. See [LICENSE](./LICENSE) for details.
