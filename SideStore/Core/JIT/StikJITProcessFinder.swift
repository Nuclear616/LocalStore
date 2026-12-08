import Foundation
import Darwin

private typealias ProcPID = Int32

@_silgen_name("proc_listallpids")
private func localstore_proc_listallpids(_ buffer: UnsafeMutableRawPointer?, _ buffersize: Int32) -> Int32

@_silgen_name("proc_pidpath")
private func localstore_proc_pidpath(_ pid: ProcPID, _ buffer: UnsafeMutableRawPointer?, _ buffersize: UInt32) -> Int32

enum StikJITProcessFinder {
    static func processID(forBundleIdentifier bundleIdentifier: String) -> ProcPID? {
        var pids = [ProcPID](repeating: 0, count: 4096)
        let byteCount = Int32(pids.count * MemoryLayout<ProcPID>.stride)
        let count = pids.withUnsafeMutableBufferPointer { buffer in
            localstore_proc_listallpids(buffer.baseAddress, byteCount)
        }
        guard count > 0 else { return nil }

        for pid in pids.prefix(Int(min(count, ProcPID(pids.count)))) where pid > 0 {
            var path = [CChar](repeating: 0, count: 4096)
            let length = path.withUnsafeMutableBufferPointer { buffer in
                localstore_proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count))
            }
            guard length > 0 else { continue }

            let executablePath = path.withUnsafeBufferPointer { buffer in
                String(cString: buffer.baseAddress!)
            }
            let executableURL = URL(fileURLWithPath: executablePath)
            let appURL = executableURL.deletingLastPathComponent()
            guard appURL.pathExtension == "app",
                  Bundle(url: appURL)?.bundleIdentifier == bundleIdentifier else { continue }
            return pid
        }
        return nil
    }

    static func launch(_ bundleIdentifier: String) -> Bool {
        guard let workspaceClass = NSClassFromString("LSApplicationWorkspace") else { return false }
        let factory = unsafeBitCast(workspaceClass, to: LSApplicationWorkspaceFactory.self)
        let workspace = factory.defaultWorkspace()
        let api = unsafeBitCast(workspace, to: LSApplicationWorkspaceInstance.self)
        return api.openApplication(withBundleID: bundleIdentifier)
    }

    static func launchAndFindProcess(bundleIdentifier: String) async throws -> ProcPID {
        if let pid = processID(forBundleIdentifier: bundleIdentifier) { return pid }
        guard launch(bundleIdentifier) else {
            throw ProcessError.couldNotLaunch
        }

        for _ in 0..<48 {
            try await Task.sleep(nanoseconds: 250_000_000)
            if let pid = processID(forBundleIdentifier: bundleIdentifier) { return pid }
        }
        throw ProcessError.processNotFound
    }

    private enum ProcessError: LocalizedError {
        case couldNotLaunch
        case processNotFound

        var errorDescription: String? {
            switch self {
            case .couldNotLaunch: return "iOS could not launch this app. Open it manually, then try again."
            case .processNotFound: return "The app opened, but its process could not be found. Keep it open and try again."
            }
        }
    }
}

@objc private protocol LSApplicationWorkspaceFactory {
    @objc static func defaultWorkspace() -> AnyObject
}

@objc private protocol LSApplicationWorkspaceInstance {
    @objc(openApplicationWithBundleID:)
    func openApplication(withBundleID bundleIdentifier: String) -> Bool
}
