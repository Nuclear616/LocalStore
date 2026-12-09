# LocalStore Tunnel Backends

LocalStore provides a shared connection configuration for the StikJIT device path:

- Interface: `10.7.1.1/32` by default
- Device peer: `10.7.0.1/32` by default
- Provider configuration keys: `TunnelIfaceIP` and `TunnelPeerIP`

The Built-In Tunnel reads the saved values from LocalStore and passes them to its
embedded Packet Tunnel Provider. The provider applies the same IPv4 peer-reflector
behavior as LocalDevVPN: it installs only the configured device-peer route and
reflects the IPv4 packets by swapping their source and destination addresses.
It does not install a default route. Apple signing, provisioning, and ordinary
internet requests therefore remain on Wi-Fi or cellular.

The LocalDevVPN option remains separately managed by the LocalDevVPN app. iOS
does not allow LocalStore to start, stop, or read another app's saved VPN
configuration. When switching to LocalDevVPN, configure the same interface and
peer values in LocalDevVPN itself before using StikJIT.

## Signing requirement

The embedded extension is packaged as
`LocalStore.app/PlugIns/BuiltInTunnelExtension.appex`. Packet Tunnel activation
requires Apple's `packet-tunnel-provider` Network Extension entitlement on the
host app and extension, authorized by the provisioning profile used to sign
both bundles. A successful unsigned/fake-signed CI archive only proves that the
extension compiled and was embedded; it does not prove iOS will authorize or
start the VPN. Free Apple ID provisioning generally does not provide this
capability. Do not treat the tunnel as operational until it is signed with an
authorized profile and tested on-device.
