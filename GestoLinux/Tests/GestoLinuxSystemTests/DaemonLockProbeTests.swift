#if os(Linux)
import Foundation
import Glibc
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
