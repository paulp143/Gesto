#if os(Linux)
import Glibc
import GestoLinuxKit

/// Whether the daemon holds its instance lock, read from /proc/locks (issue #252). The probe never opens or locks
/// the lock file itself, so it cannot make a daemon that starts at the same moment exit as "already running".
/// Every failure counts as not running: the worst case is a start that the daemon ends quietly.
public enum DaemonLockProbe {
    public static func status(lockFile: String?) -> DaemonStatus {
        status(lockFile: lockFile, procLocksPath: "/proc/locks")
    }

    static func status(lockFile: String?, procLocksPath: String) -> DaemonStatus {
        guard let lockFile else { return .notRunning }
        // lstat, as in UnixDomainSocket: the daemon creates a plain file. For a symlink the inode would be the
        // link's, which /proc/locks does not list, so the answer stays "not running" (the safe side).
        var info = stat()
        guard lstat(lockFile, &info) == 0 else { return .notRunning }
        let identity = LockFileIdentity(device: UInt64(info.st_dev), inode: UInt64(info.st_ino))
        guard let text = readText(procLocksPath) else { return .notRunning }
        return ProcLocks.hasExclusiveFlock(in: text, on: identity) ? .running : .notRunning
    }

    /// Reads at most 4 MiB until end of file. procfs reports size 0, so the size cannot be used.
    private static func readText(_ path: String) -> String? {
        let descriptor = open(path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        let limit = 4 * 1024 * 1024
        var bytes: [UInt8] = []
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        while bytes.count < limit {
            let count = chunk.withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
            if count < 0 { return nil }
            if count == 0 { break }
            bytes.append(contentsOf: chunk[0..<count])
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
#endif
