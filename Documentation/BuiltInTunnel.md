# LocalStore Tunnel Backends

LocalStore supports two selectable providers for the StikJIT device path:

1. **Built-In** — the Packet Tunnel Provider embedded in LocalStore.
2. **LocalDevVPN** — an existing LocalDevVPN configuration installed on the device.

Both use LocalDevVPN's established provider bundle identifier
(`com.jkcoxson.LocalDevVPN.TunnelProv`) when selecting the external provider,
and its configuration keys `TunnelIfaceIP` and `TunnelPeerIP`. The default
virtual interface and peer are `10.7.1.1/32` and `10.7.0.1/32`.

LocalStore deliberately does not overwrite the external LocalDevVPN provider
configuration. It finds that provider by its bundle identifier and starts or
stops the existing saved configuration. The user must have installed and
configured LocalDevVPN at least once for this mode to be available.

The built-in provider is separately packaged and requires its own authorized
Packet Tunnel entitlement and provisioning profile. Both providers are
mutually exclusive at a time; disconnect before switching.

Only the device peer route is intended to be sent through the tunnel. Normal
Apple signing, provisioning, and internet requests remain on Wi-Fi or cellular.
