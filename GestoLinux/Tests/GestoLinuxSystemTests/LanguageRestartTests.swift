#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import GestoLinuxSystem

/// The language restart (issue #262): which process may be signalled. The signal itself is not sent in a test.
@Suite("Language restart")
struct LanguageRestartTests {
    @Test func noHolderMeansNoDaemon() throws {
        let path = try DaemonLockProbeTests.makeLockPath()
        let descriptor = try DaemonLockProbeTests.openLockFile(path)
        defer { close(descriptor); unlink(path) }
        #expect(DaemonLockProbe.holder(lockFile: path) == nil)
        #expect(LanguageRestart.restartDaemon(lockFile: path, daemonExecutable: "/usr/bin/true") == .noDaemon)
    }

    @Test func missingLockFileMeansNoDaemon() {
        #expect(DaemonLockProbe.holder(lockFile: nil) == nil)
        #expect(LanguageRestart.restartDaemon(lockFile: "/dev/shm/gesto-missing-\(UUID().uuidString).lock", daemonExecutable: "/usr/bin/true") == .noDaemon)
    }

    @Test func holderIsThePidOfTheLockOwner() throws {
        let path = try DaemonLockProbeTests.makeLockPath()
        let descriptor = try DaemonLockProbeTests.openLockFile(path)
        defer { close(descriptor); unlink(path) }
        try #require(flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        #expect(DaemonLockProbe.holder(lockFile: path) == getpid())
    }

    @Test func aHolderThatIsNotTheDaemonIsNeverSignalled() throws {
        let path = try DaemonLockProbeTests.makeLockPath()
        let descriptor = try DaemonLockProbeTests.openLockFile(path)
        defer { close(descriptor); unlink(path) }
        try #require(flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        // The holder is this test process, whose executable is not "/usr/bin/true": the restart must refuse.
        #expect(LanguageRestart.restartDaemon(lockFile: path, daemonExecutable: "/usr/bin/true") == .failed)
        #expect(LanguageRestart.restartDaemon(lockFile: path, daemonExecutable: "/does/not/exist") == .failed)
    }
}
#endif
