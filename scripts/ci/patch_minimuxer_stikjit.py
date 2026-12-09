#!/usr/bin/env python3
"""Apply LocalStore's StikJIT launch-by-bundle-ID API to its pinned Minimuxer submodule.

The upstream submodule currently exposes debugApp(), which only attaches to an
already-running process. StikDebug instead uses RemoteServer process control to
launch by bundle ID and obtain the device PID. This patch exposes that operation
without duplicating the Remote Pairing transport.
"""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SUBMODULE = ROOT / "Dependencies" / "minimuxer"
EXPECTED_COMMIT = "f7799c48a95a09ec4c94a8df58b0a55e0d8bb2bb"

def fail(message: str) -> None:
    raise SystemExit(f"[Minimuxer StikJIT patch] ERROR: {message}")

if not SUBMODULE.is_dir():
    fail("Dependencies/minimuxer is missing. Check out submodules recursively.")

actual_commit = subprocess.check_output(
    ["git", "-C", str(SUBMODULE), "rev-parse", "HEAD"], text=True
).strip()
if actual_commit != EXPECTED_COMMIT:
    fail(f"Unexpected Minimuxer revision {actual_commit}; expected {EXPECTED_COMMIT}. Review the patch before updating it.")

api_path = SUBMODULE / "DeviceGateway" / "DeviceGatewayAPI.swift"
gateway_path = SUBMODULE / "DeviceGateway" / "idevice" / "IdeviceGateway.swift"
api = api_path.read_text()
gateway = gateway_path.read_text()

api_marker = "    func debugApp(appId: String) async throws\n"
api_addition = "    func launchApp(bundleId: String) async throws -> UInt32\n"
if api_addition not in api:
    if api_marker not in api:
        fail("Could not find DeviceGatewayAPI.debugApp declaration.")
    api = api.replace(api_marker, api_addition + api_marker, 1)

api_extension_marker = "public extension DeviceGatewayAPI {\n"
api_default_extension = """public extension DeviceGatewayAPI {
    func launchApp(bundleId: String) async throws -> UInt32 {
        throw DeviceGatewayError(.unsupportedOperation,
                                 reason: "launchApp(bundleId:) is only available through the IDevice Remote Pairing gateway.")
    }

"""
if api_default_extension not in api:
    if api_extension_marker not in api:
        fail("Could not find DeviceGatewayAPI default extension.")
    api = api.replace(api_extension_marker, api_default_extension, 1)

public_marker = """    public func debugApp(appId: String) async throws {
        try await withFFIDispatch {
            try self.syncDebugApp(appId: appId)
        }
    }
"""
public_addition = """    /// Launches an app suspended through RemoteServer process control
    /// and returns the PID assigned by the device. This mirrors StikDebug's
    /// process_control_launch_app path without attaching a debugger here.
    public func launchApp(bundleId: String) async throws -> UInt32 {
        try await withFFIDispatch {
            try self.syncLaunchApp(bundleId: bundleId)
        }
    }

"""
if "public func launchApp(bundleId: String)" not in gateway:
    if public_marker not in gateway:
        fail("Could not find IdeviceGateway.debugApp public implementation.")
    gateway = gateway.replace(public_marker, public_addition + public_marker, 1)

sync_marker = "    private func syncDebugApp(appId: String) throws {\n"
sync_addition = """    private func syncLaunchApp(bundleId: String) throws -> UInt32 {
        debugLog("[IdeviceGateway] launchApp() requested for bundle ID: \\(bundleId)")
        try verifyInitialized()
        guard pairingFileType == .rppairing else {
            throw IdeviceGatewayError(.unsupportedOperation,
                                      reason: "Launching apps for built-in StikJIT requires a RemotePairing connection.")
        }

        // Reuse the exact Remote Pairing adapter/handshake already owned by
        // Minimuxer. StikDebug uses these same RemoteServer and process-control
        // services to launch an app and receive its device-side PID.
        try ensureRPConnection()

        var remoteServer: OpaquePointer?
        if let ffiError = remote_server_connect_rsd(adapter, handshake, &remoteServer) {
            let message = getErrorMessage(from: ffiError)
            safeFreeError(ffiError)
            throw IdeviceGatewayError(.serviceError,
                                      reason: "Failed to connect RemoteServer: \\(message)")
        }
        guard let remoteServer else {
            throw IdeviceGatewayError(.serviceError, reason: "RemoteServer handle was not created.")
        }
        defer { remote_server_free(remoteServer) }

        var processControl: OpaquePointer?
        if let ffiError = process_control_new(remoteServer, &processControl) {
            let message = getErrorMessage(from: ffiError)
            safeFreeError(ffiError)
            throw IdeviceGatewayError(.serviceError,
                                      reason: "Failed to create process-control client: \\(message)")
        }
        guard let processControl else {
            throw IdeviceGatewayError(.serviceError, reason: "Process-control handle was not created.")
        }
        defer { process_control_free(processControl) }

        var pid: UInt64 = 0
        let ffiError = bundleId.withCString { bundleIDPointer in
            process_control_launch_app(
                processControl,
                bundleIDPointer,
                nil, 0,
                nil, 0,
                true,
                false,
                &pid
            )
        }
        if let ffiError {
            let message = getErrorMessage(from: ffiError)
            safeFreeError(ffiError)
            throw IdeviceGatewayError(.serviceError,
                                      reason: "Failed to launch app by bundle ID: \\(message)")
        }
        guard pid > 0, pid <= UInt64(UInt32.max) else {
            throw IdeviceGatewayError(.serviceError,
                                      reason: "The device returned an invalid process ID (\\(pid)).")
        }

        debugLog("[IdeviceGateway] Launched \\(bundleId) with device PID \\(pid)")
        return UInt32(pid)
    }

"""
if "private func syncLaunchApp(bundleId: String)" not in gateway:
    if sync_marker not in gateway:
        fail("Could not find IdeviceGateway.syncDebugApp implementation.")
    gateway = gateway.replace(sync_marker, sync_addition + sync_marker, 1)

api_path.write_text(api)
gateway_path.write_text(gateway)
print("[Minimuxer StikJIT patch] Applied launchApp(bundleId:) to DeviceGatewayAPI and IdeviceGateway.")
