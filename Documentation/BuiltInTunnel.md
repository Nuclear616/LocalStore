# Built-In Tunnel (Retired)

The embedded Packet Tunnel Provider is retired from the LocalStore user flow. It required Apple's `packet-tunnel-provider` Network Extension entitlement and could not be activated by the free Personal Team profile used for current development.

The former peer-reflector implementation was not a complete RemotePairing transport and must not be described as a working VPN or StikJIT connection. The settings UI has been replaced with Remote Relay configuration. See `Documentation/RemoteRelay.md` for the replacement architecture and the work still required before remote pairing can be considered functional.
