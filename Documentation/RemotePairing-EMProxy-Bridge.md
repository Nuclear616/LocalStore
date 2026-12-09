# RemotePairingKit / EMProxy integration investigation

Status: architecture investigation; no transport integration is claimed yet.

## Findings

The LocalStore submodule is pinned to SideStore/minimuxer commit
`f7799c48a95a09ec4c94a8df58b0a55e0d8bb2bb`. Its public Swift wrapper
(`Sources/EMProxyImpl.swift`) exposes only:

- `setHandshakeClient(host:port:enabled:)`
- `start(host:port:)`
- `stop()`

Starting EMProxy launches its native server and performs a TCP probe/handshake
against the configured VPN peer. The public API does not expose an API for
injecting externally received packets, attaching a custom socket, or replacing
the WireGuard transport.

RemotePairingKit exposes a different interface:

- RPPairing socket connection and pair verification
- CDTunnel listener creation and TLS-PSK tunnel establishment
- raw IPv6 packet send/receive
- an RSD client and service-port lookup
- generic service streams

Therefore, RemotePairingKit cannot currently be "plugged into" EMProxy through
its public API. A true EMProxy patch would require changes to EMProxy's native
implementation, not just a Swift wrapper around the two public APIs.

## Recommended architecture

Keep the existing EMProxy backend for its existing Lockdown/Minimuxer use.
Add a separate RemotePairing CDTunnel backend for modern RPPairing devices.
The backend should:

1. Load the user's existing RemotePairing pairing file without rewriting it.
2. Establish/verify RPPairing and create the CDTunnel.
3. Expose the tunnel's raw IPv6 packet I/O to a packet-tunnel provider.
4. Preserve the RSD endpoint returned by the CDTunnel handshake; do not
   hardcode localhost or a fixed RSD port.
5. Let StikJIT continue receiving the original pairing data and using its
   existing JIT APIs until a separately tested StikJIT transport integration
   exists.

A later EMProxy bridge is possible only if a native packet/socket boundary is
added to EMProxy. It must not fake a VPN connection or pretend that EMProxy's
TCP probe proves CDTunnel connectivity.

## Integration blockers to resolve before shipping

- RemotePairingKit is AGPL-3.0. LocalStore's repository is also AGPL-3.0,
  so the license family is compatible in principle; preserve its notices,
  publish corresponding source and document the dependency.
- RemotePairingKit's C API identity parser reads XML by searching literal
  plist tags. It does not use Apple's PropertyList parser and may reject or
  misread valid binary plists, escaped strings, or differently formatted XML.
  LocalStore should parse the original plist with Foundation and pass validated
  key material through a narrow bridge, or improve the upstream parser.
- The C API represents the identity as fixed-size buffers (32-byte keys and a
  64-byte identifier). Validate lengths and termination before crossing the
  C boundary. Never log key material or pairing contents.
- The package's public API uses blocking native socket operations and starts a
  background reader thread for CDTunnel. Calls must run off the main thread,
  have explicit cancellation/close handling, and be audited for thread safety.
- RemotePairingKit's own RSD implementation must be tested against the exact
  iOS versions and device services LocalStore targets before it replaces any
  existing StikJIT/idevice path.
- The package's SwiftPM manifest uses a prebuilt OpenSSL XCFramework. Verify
  its archive, checksum, device/simulator slices, and Xcode build compatibility
  in CI before enabling it in production targets.

## Implementation sequence

1. Add a small, isolated Swift/C bridge for RemotePairingKit and unit-test
   plist validation, C buffer conversion, error mapping, and lifecycle.
2. Add a dedicated RemotePairing CDTunnel transport implementation to the
   Network Extension target, with packet framing and shutdown tests.
3. Verify RSD discovery and service connectivity on a real device.
4. Only then evaluate whether EMProxy needs a native extension or whether the
   RemotePairing backend should remain independent.
5. Validate StikJIT prepare/JIT end-to-end without modifying its pairing data.

## Current non-goals

- Do not remove LocalDevVPN yet.
- Do not replace StikJIT's pairing or JIT logic.
- Do not claim Apple signing traffic or arbitrary installed-app traffic is
  routed by this device-service tunnel.
- Do not report the feature as working until a real-device test succeeds.
