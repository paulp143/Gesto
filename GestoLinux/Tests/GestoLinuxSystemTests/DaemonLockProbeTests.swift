#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

/// The status probe for the daemon's instance lock (issue #252). The lock file lives on /dev/shm, a tmpfs like
/// /run/user/<uid>: inside a container /tmp can report another device number than /proc/locks.
@Suite("Daemon lock probe")
struct DaemonLockProbeTests {
    static func makeLockPath() throws -> String {
        try #require(access("/dev/shm", W_OK) == 0, "needs a writable /dev/shm")
        return "/dev/shm/gesto-probe-\(UUID().uuidString).lock"
    }

    /// Opens the lock file as a daemon would and returns the descriptor; the caller keeps it open.
    static func openLockFile(_ path: String) throws -> Int32 {
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        try #require(descriptor >= 0)
        return descriptor
    }

    @Test func missingFileIsNotRunning() throws {
        let path = try Self.makeLockPath()
        #expect(DaemonLockProbe.status(lockFile: path) == .notRunning)
        #expect(access(path, F_OK) != 0, "the probe must never create the lock file")
    }

    @Test func nilPathIsNotRunning() {
        #expect(DaemonLockProbe.status(lockFile: nil) == .notRunning)
    }

    @Test func heldExclusiveFlockIsRunning() throws {
        let path = try Self.makeLockPath()
        let holder = try Self.openLockFile(path)
        defer { close(holder); unlink(path) }
        try #require(flock(holder, LOCK_EX | LOCK_NB) == 0)
        #expect(DaemonLockProbe.status(lockFile: path) == .running)
    }

    @Test func releasedLockIsNotRunning() throws {
        let path = try Self.makeLockPath()
        let holder = try Self.openLockFile(path)
        defer { close(holder); unlink(path) }
        try #require(flock(holder, LOCK_EX | LOCK_NB) == 0)
        try #require(flock(holder, LOCK_UN) == 0)
        #expect(DaemonLockProbe.status(lockFile: path) == .notRunning)
    }

    @Test func sharedLockIsNotRunning() throws {
        let path = try Self.makeLockPath()
        let holder = try Self.openLockFile(path)
        defer { close(holder); unlink(path) }
        try #require(flock(holder, LOCK_SH | LOCK_NB) == 0)
        #expect(DaemonLockProbe.status(lockFile: path) == .notRunning)
    }

    @Test func unreadableProcLocksIsNotRunning() throws {
        let path = try Self.makeLockPath()
        let holder = try Self.openLockFile(path)
        defer { close(holder); unlink(path) }
        try #require(flock(holder, LOCK_EX | LOCK_NB) == 0)
        #expect(DaemonLockProbe.status(lockFile: path, procLocksPath: "/nonexistent") == .notRunning)
    }

    /// The daemon locks the target of a symlink, so the probe must look at the target too.
    @Test func symlinkedLockFileFollowsTheTarget() throws {
        let target = try Self.makeLockPath()
        let link = try Self.makeLockPath()
        let holder = try Self.openLockFile(target)
        defer { close(holder); unlink(target); unlink(link) }
        try #require(flock(holder, LOCK_EX | LOCK_NB) == 0)
        try #require(symlink(target, link) == 0)
        #expect(DaemonLockProbe.status(lockFile: link) == .running)
    }

    /// A read error on /proc/locks (here: a directory) counts as not running, even while the lock is held.
    @Test func readFailureOnProcLocksIsNotRunning() throws {
        let path = try Self.makeLockPath()
        let holder = try Self.openLockFile(path)
        defer { close(holder); unlink(path) }
        try #require(flock(holder, LOCK_EX | LOCK_NB) == 0)
        #expect(DaemonLockProbe.status(lockFile: path, procLocksPath: "/dev/shm") == .notRunning)
    }

    /// At the 4 MiB cap the text is cut inside the inode digits of a line that belongs to another file. Without
    /// the cut-off of the unterminated last line, that partial number would match the held lock.
    @Test func truncatedLastLineAtTheCapNeverMatches() throws {
        let path = try Self.makeLockPath()
        let holder = try Self.openLockFile(path)
        defer { close(holder); unlink(path) }
        try #require(flock(holder, LOCK_EX | LOCK_NB) == 0)
        var info = stat()
        try #require(lstat(path, &info) == 0)
        let identity = LockFileIdentity(device: UInt64(info.st_dev), inode: UInt64(info.st_ino))
        let prefix = "1: FLOCK  ADVISORY  WRITE 1 \(String(identity.major, radix: 16)):"
            + "\(String(identity.minor, radix: 16)):\(identity.inode)"
        // The digits of the held inode end exactly at the cap; the line goes on with a digit of another inode.
        let limit = 4 * 1024 * 1024
        let procPath = try Self.makeLockPath()
        defer { unlink(procPath) }
        let text = String(repeating: "\n", count: limit - prefix.utf8.count) + prefix + "7 0 EOF\n"
        try text.write(toFile: procPath, atomically: false, encoding: .utf8)
        #expect(DaemonLockProbe.status(lockFile: path, procLocksPath: procPath) == .notRunning)
    }

    /// After a probe, a daemon that starts now still gets the lock at once.
    @Test func probeNeverBlocksALockingDaemon() throws {
        let path = try Self.makeLockPath()
        let first = try Self.openLockFile(path)
        defer { close(first); unlink(path) }
        _ = DaemonLockProbe.status(lockFile: path)
        let second = try Self.openLockFile(path)
        defer { close(second) }
        #expect(flock(second, LOCK_EX | LOCK_NB) == 0)
    }
}
#endif
