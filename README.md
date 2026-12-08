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

## Contributing

Please see [CONTRIBUTING.md](./CONTRIBUTING.md).

## Credits

LocalStore is made possible by the work of the [SideStore](https://github.com/SideStore/SideStore), [AltStore](https://github.com/altstoreio/AltStore), and the developers of the supporting open-source projects linked above. Their original licenses and attribution notices remain applicable.

## License

This project is licensed under the **AGPLv3 license**.
