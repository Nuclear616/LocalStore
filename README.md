# LocalStore

> LocalStore brings the tools and services needed for iOS app sideloading together in one app.

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL%20v3-blue.svg)](https://www.gnu.org/licenses/agpl-3.0)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](https://makeapullrequest.com)

## About

LocalStore's goal is to make iOS sideloading simpler by packaging the essential sideloading functionality and supporting components into a single app. Instead of having to manage a collection of separate tools, users should be able to handle the core sideloading workflow from one place.

The project focuses on bringing together app signing, installation, refreshing, device pairing, and related sideloading utilities, with optional features such as JIT support where the device and iOS version allow it. Exact feature availability depends on the app build, iOS version, and required device permissions or pairing setup.

LocalStore is built on the work of the SideStore and AltStore projects. It retains and builds upon upstream components where useful, while developing a more unified LocalStore experience.

## Project Overview

LocalStore is based on the SideStore codebase, itself built upon ideas and components from [AltStore](https://github.com/rileytestut/AltStore). The iOS app contains the user-facing interface and much of the logic for managing sideloaded apps.

The project also uses supporting technologies and components from the wider sideloading ecosystem, including:

- [EM Proxy](https://github.com/jkcoxson/em_proxy) — networking functionality used by the upstream SideStore project.
- [LocalDevVPN](https://github.com/jkcoxson/LocalDevVPN) — an upstream component used for supported on-device networking and pairing workflows.
- [Minimuxer](https://github.com/jkcoxson/minimuxer) — lockdown multiplexing functionality.
- [Roxas](https://github.com/rileytestut/roxas) — shared iOS development utilities originating from AltStore.

These components and their requirements may vary by feature and supported device configuration.

## Requirements

- Xcode (use the version specified by the repository's build workflow)
- Rustup for building Rust-based components
- A supported iOS device and the required Apple account, pairing, and permissions for the sideloading features being used

## Pairing compatibility

LocalStore supports the RemotePairing format used by iOS 17.4 and later. Legacy Lockdown pairing files used by iOS 17.3 and earlier are not supported; the app accepts RemotePairing records only.

## Supported iOS versions

| iOS version | Support |
| --- | --- |
| **iOS 17.4 and later** | Minimum supported range; compatibility may vary by release |
| iOS 17.0–17.3 | Not supported |
| iOS 16 and earlier | Not supported |

**Minimum deployment target: iOS 17.4.** Builds from the current development line are intended for iOS 17.4 or later. Do not expect builds targeting this line to install or run on iOS 17.0–17.3 or iOS 16.

A minimum deployment target does not guarantee that every feature works on every later iOS release. Newer iOS versions may introduce changes that require additional compatibility work.

## Requirements and feature notes

- A supported iPhone or iPad running iOS/iPadOS 17.4 or later.
- An Apple ID and a valid signing method to install and refresh apps.
- Device pairing configured for features that communicate with a connected device.
- A network connection for signing, provisioning, and app installation tasks.
- JIT availability depends on the device, iOS version, pairing state, and the JIT workflow being used.
- Built-in packet-tunnel functionality is experimental and must be confirmed on a physical device. Embedding the tunnel extension in an IPA does **not** by itself mean iOS will authorize or activate it; Packet Tunnel use requires the appropriate Apple Network Extension entitlement and provisioning support.
- Keep the existing LocalDevVPN workflow available as a fallback until the built-in tunnel is verified on-device.

## Contributing

Please see [CONTRIBUTING.md](./CONTRIBUTING.md).

## Credits

LocalStore is made possible by the work of the [SideStore](https://github.com/SideStore/SideStore), [AltStore](https://github.com/altstoreio/AltStore), and the developers of the supporting open-source projects linked above. Their original licenses and attribution notices remain applicable.

## License

This project is licensed under the **AGPLv3 license**.
