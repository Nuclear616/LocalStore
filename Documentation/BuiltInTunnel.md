# LocalStore Built-In Tunnel

The built-in tunnel is a local-only Packet Tunnel Provider intended to provide the
virtual peer address used by StikJIT/Remote Service Discovery.

## Design

- Provider bundle identifier: `$(MAIN_BUNDLE_IDENTIFIER).BuiltInTunnelProvider`
- Virtual interface: `10.7.1.1/32`
- Local peer route: `10.7.0.1/32`
- Only the peer address is included in the tunnel route.
- The default route is explicitly excluded. Apple signing, provisioning, and all
  other internet requests continue over ordinary Wi-Fi or cellular connectivity.
- The iOS Network Extension process owns the tunnel lifecycle, so it can remain
  active when LocalStore is backgrounded and another app is opened.

## Signing requirement

The host app and extension both require Apple's Network Extension capability
with the `packet-tunnel-provider` entitlement. The extension must be embedded
and signed with a provisioning profile that authorizes this capability. An
unsigned CI IPA or a free provisioning profile without this entitlement cannot
activate the tunnel. This is a platform signing requirement, not a runtime toggle
that LocalStore can bypass.

## Implementation note

This implementation uses the documented NetworkExtension APIs and an
independent local IPv4 packet reflector. It is not a copied or rebranded build of
LocalDevVPN. It does not establish a remote VPN server connection.
