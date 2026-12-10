# LocalStore Remote Relay

## Migration away from Built-In VPN

The embedded Packet Tunnel Provider is not a viable default for this project:
activation requires Apple's Network Extension packet-tunnel entitlement on the
app and extension provisioning profiles. A free Personal Team profile does not
provide that entitlement in the user's current signing setup.

The settings screen is therefore being migrated to a Remote Pairing relay
configuration. It must not call NETunnelProviderManager, start a packet tunnel,
or report a VPN connection state.

## Traffic separation

- Apple account authentication, Anisette, app signing, and app installation
  continue to use LocalStore's ordinary HTTPS networking.
- Only RemotePairing / RPPairing / CDTunnel device communication belongs on
  the remote relay.
- This is not a system-wide VPN and does not automatically proxy traffic from
  other installed apps.

## Required implementation before this can be called working

1. Deploy a reachable relay service with authenticated client registration.
2. Implement an encrypted, framed transport for RemotePairing/CDTunnel traffic.
3. Integrate the client transport with StikJIT's RSD discovery and service
   streams without rewriting the user's pairing file.
4. Add cancellation, reconnect, timeout, and credential storage handling.
5. Verify Prepare Device and Enable JIT on a real iPhone and paired device.

The current UI only stores an HTTPS relay base URL. It deliberately does not
claim that a server is reachable or that pairing works. A URL by itself is not
a functioning relay.
