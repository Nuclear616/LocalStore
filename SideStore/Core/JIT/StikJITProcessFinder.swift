import Foundation
import Darwin

private typealias ProcPID = Int32

@_silgen_name("proc_listallpids")
private func localstore_proc_listallpids(_ buffer: UnsafeMutablePointer<ProcPID>?, _ buffersize: Int32) -> Int32

@_silgen_name("proc_pidpath")
private func localstore_proc_pidpath(_ pid: ProcPID, _ buffer: UnsafeMutablePointer<CChar>?, _ buffersize: UInt32) -> Int32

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
}
