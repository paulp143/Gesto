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

    /// The device number is the one of the lock file's filesystem. On btrfs subvolumes /proc/locks may print another
    /// number; then the answer is "not running", which only enables a start that the daemon ends quietly.
    static func status(lockFile: String?, procLocksPath: String) -> DaemonStatus {
        holder(lockFile: lockFile, procLocksPath: procLocksPath) != nil ? .running : .notRunning
    }

    /// The pid holding the daemon's lock, or nil (same rules as `status`).
    public static func holder(lockFile: String?) -> Int32? {
        holder(lockFile: lockFile, procLocksPath: "/proc/locks")
    }

    static func holder(lockFile: String?, procLocksPath: String) -> Int32? {
        guard let lockFile else { return nil }
        // The daemon's open call follows a symlink and locks the target. realpath resolves the same way without
        // opening anything, so the inode is the one /proc/locks lists.
        guard let resolved = realpath(lockFile, nil) else { return nil }
        defer { free(resolved) }
        var info = stat()
        guard lstat(String(cString: resolved), &info) == 0 else { return nil }
        let identity = LockFileIdentity(device: UInt64(info.st_dev), inode: UInt64(info.st_ino))
        guard let text = readText(procLocksPath) else { return nil }
        return ProcLocks.exclusiveFlockHolder(in: text, on: identity)
    }

    /// Reads at most 4 MiB until end of file. procfs reports size 0, so the size cannot be used. At the cap the last
    /// line may be cut: it is dropped, because a cut inode number could match another file.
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
        if bytes.count >= limit, let lastNewline = bytes.lastIndex(of: UInt8(ascii: "\n")) {
            bytes.removeSubrange((lastNewline + 1)...)
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
#endif
