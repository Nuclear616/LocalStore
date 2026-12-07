# Agent Guidelines for LocalStore

This file describes how AI coding agents and human contributors may work in
LocalStore.

## Project Overview

LocalStore is an independent project based on SideStore. It aims to combine
on-device app signing and installation with integrated local connectivity,
EMProxy controls, and JIT/debugging functionality.

The project is written primarily in Swift and built with Xcode. Preserve existing
behavior outside the intended change, avoid broad refactors in signing or
networking code, and test changes on supported iOS versions whenever practical.
Do not commit pairing files, certificates, private keys, anisette data, Apple
IDs, passwords, device UDIDs, or other personal credentials.

## AI-Assisted Development

AI coding agents are explicitly permitted to assist with LocalStore development.

Agents may, when requested by the repository owner or an authorized contributor:

- Read, inspect, explain, create, edit, refactor, and delete project files.
- Generate complete or partial source code, tests, documentation, build scripts,
  configuration, and workflows.
- Integrate and adapt code from other projects when their licenses permit it.
- Inspect build failures, propose fixes, and help validate changes.
- Create branches and commits, and assist with release preparation.

There is no restriction on AI-generated code solely because a contributor is new.
Contributors may use AI assistance without first establishing whether they are
new or long-time contributors.

### Human review and responsibility

- The repository owner remains responsible for deciding what is merged and
  released.
- AI-generated changes should be reviewed for correctness, security, licensing,
  privacy, and compatibility before release.
- Agents must clearly state what they changed and what was or was not tested.
- Never claim a build, test, installation, or device validation succeeded unless
  it was actually run and its result was checked.
- Ask before destructive changes, publishing releases, changing repository
  visibility, or using paid build resources.
- Do not expose secrets in source code, logs, generated artifacts, or commits.

## Licensing and Third-Party Code

Before copying, adapting, or redistributing code or assets from another project:

- Check the source project's current license and any additional notices.
- Follow attribution, source-disclosure, redistribution, and modification terms.
- Do not assume that publicly available or open-source code has no reuse
  restrictions.
- Keep required copyright and license notices.
- If permission is required and is not available, do not copy the restricted
  material; propose an independently implemented alternative instead.

Document significant third-party components and their licenses in the project
documentation.

## Security and Sensitive Data

Never commit or publish:

- Pairing files or pairing records.
- Certificates, private keys, provisioning secrets, or signing credentials.
- Apple IDs, passwords, authentication tokens, or anisette data.
- Device UDIDs or other personal device identifiers.
- VPN profiles containing private credentials or other secrets.

Use placeholders and local configuration for sensitive values. Avoid logging
pairing data, authentication material, or private network credentials.

## Project Structure and Architecture

- Keep changes focused and consistent with the existing project architecture.
- Preserve SideStore signing, installation, refresh, and pairing behavior unless
  the task explicitly requires changing it.
- iOS VPN functionality must use the appropriate Network Extension target and
  entitlements; do not assume a packet tunnel can run as ordinary main-app code.
- Keep helper extensions, app groups, IPC, and shared configuration aligned
  with Apple's platform requirements.
- Prefer modern Swift Concurrency (async/await, Task, actors) where it fits
  the surrounding code.
- Avoid unrelated formatting changes and broad refactors.

## Building and Testing

Local iOS builds require macOS and a compatible version of Xcode. Follow the
project's current Makefile, Xcode project settings, and CI workflows.

Before considering a change complete:

- Run relevant unit tests, build checks, and static validation when available.
- Check target membership, entitlements, provisioning requirements, and embedded
  extension configuration for changes involving app extensions.
- Test on actual supported devices for VPN, pairing, signing, and JIT behavior
  when practical; simulator success alone does not prove device functionality.
- Report unavailable hardware, signing, or build requirements honestly.

## Git and GitHub

AI agents may assist with repository operations when explicitly requested.
Prefer focused branches and reviewable commits. Do not force-push, rewrite shared
history, change repository visibility, or publish a release without explicit
authorization from the repository owner.

Commit messages and documentation should accurately describe the actual changes.
Do not claim unverified functionality.

## Project Priorities

LocalStore's intended direction includes:

- Retaining SideStore's app signing, installation, and refresh functionality.
- Integrating EMProxy configuration and lifecycle controls.
- Providing a built-in VPN experience through an embedded Network Extension,
  subject to iOS entitlements and provisioning requirements.
- Integrating StikJIT functionality to replace the existing SideJITServer-based
  JIT path, subject to the StikJIT integration requirements and license.
- Providing pairing-file management, JIT status, and useful diagnostics inside
  LocalStore.

These are project goals, not claims that the features are already implemented.
