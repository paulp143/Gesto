import Testing
@testable import GestoLinuxKit

/// Parsing of /proc/locks for the single-instance lock of the daemon (issue #252). Lines have the kernel format
/// `<id>: [-> ]FLOCK  ADVISORY  WRITE <pid> <major hex>:<minor hex>:<inode dec> 0 EOF`.
@Suite("Proc locks")
struct ProcLocksTests {
    static let file = LockFileIdentity(major: 0x00, minor: 0x2d, inode: 1234)

    @Test func findsHeldWriteFlock() {
        let text = "1: FLOCK  ADVISORY  WRITE 4242 00:2d:1234 0 EOF\n"
        #expect(ProcLocks.hasExclusiveFlock(in: text, on: Self.file))
    }

    @Test func ignoresWaiters() {
        let text = "1: -> FLOCK  ADVISORY  WRITE 4243 00:2d:1234 0 EOF"
        #expect(!ProcLocks.hasExclusiveFlock(in: text, on: Self.file))
    }

    @Test func ignoresReadFlock() {
        let text = "1: FLOCK  ADVISORY  READ 4242 00:2d:1234 0 EOF"
        #expect(!ProcLocks.hasExclusiveFlock(in: text, on: Self.file))
    }

    @Test func ignoresPosixAndOFDLocks() {
        let text = """
            1: POSIX  ADVISORY  WRITE 4242 00:2d:1234 0 EOF
            2: OFDLCK  ADVISORY  WRITE -1 00:2d:1234 0 EOF
            """
        #expect(!ProcLocks.hasExclusiveFlock(in: text, on: Self.file))
    }

    @Test func requiresSameDeviceAndInode() {
        #expect(!ProcLocks.hasExclusiveFlock(in: "1: FLOCK  ADVISORY  WRITE 1 00:2d:1235 0 EOF", on: Self.file))
        #expect(!ProcLocks.hasExclusiveFlock(in: "1: FLOCK  ADVISORY  WRITE 1 01:2d:1234 0 EOF", on: Self.file))
        #expect(!ProcLocks.hasExclusiveFlock(in: "1: FLOCK  ADVISORY  WRITE 1 00:2e:1234 0 EOF", on: Self.file))
    }

    @Test func parsesWideHexMajor() {
        let wide = LockFileIdentity(major: 0x103, minor: 0x02, inode: 77)
        let text = "1: FLOCK  ADVISORY  WRITE 1 103:02:77 0 EOF"
        #expect(ProcLocks.hasExclusiveFlock(in: text, on: wide))
    }

    @Test func ignoresNoneDevice() {
        let text = "2: FLOCK  ADVISORY  WRITE 1 <none>:0 0 EOF"
        #expect(!ProcLocks.hasExclusiveFlock(in: text, on: Self.file))
    }

    @Test func emptyAndGarbageInputIsNotRunning() {
        #expect(!ProcLocks.hasExclusiveFlock(in: "", on: Self.file))
        #expect(!ProcLocks.hasExclusiveFlock(in: "garbage", on: Self.file))
        #expect(!ProcLocks.hasExclusiveFlock(in: "1:", on: Self.file))
    }

    @Test func findsLockAmongOtherLines() {
        let text = """
            1: POSIX  ADVISORY  WRITE 10 00:2d:99 0 EOF
            2: FLOCK  ADVISORY  WRITE 11 00:2d:98 0 EOF
            3: FLOCK  ADVISORY  WRITE 12 00:2d:1234 0 EOF
            """
        #expect(ProcLocks.hasExclusiveFlock(in: text, on: Self.file))
    }

    /// Values are literals from glibc's makedev: makedev(0x1234, 0x12345) == 0x100012323445.
    @Test func decodesGlibcDevT() {
        let wide = LockFileIdentity(device: 0x1_0001_2323_445, inode: 9)
        #expect(wide.major == 0x1234)
        #expect(wide.minor == 0x12345)
        #expect(wide.inode == 9)
        #expect(LockFileIdentity(device: 0x802, inode: 1) == LockFileIdentity(major: 8, minor: 2, inode: 1))
        #expect(LockFileIdentity(device: 45, inode: 1) == LockFileIdentity(major: 0, minor: 45, inode: 1))
        #expect(LockFileIdentity(device: 0x10303, inode: 1) == LockFileIdentity(major: 259, minor: 3, inode: 1))
    }

    @Test func readsTheHolderPid() {
        let text = "1: FLOCK  ADVISORY  WRITE 4242 00:2d:1234 0 EOF"
        #expect(ProcLocks.exclusiveFlockHolder(in: text, on: Self.file) == 4242)
    }

    @Test func holderIgnoresWaitersAndOtherFiles() {
        #expect(ProcLocks.exclusiveFlockHolder(in: "1: -> FLOCK  ADVISORY  WRITE 4242 00:2d:1234 0 EOF", on: Self.file) == nil)
        #expect(ProcLocks.exclusiveFlockHolder(in: "1: FLOCK  ADVISORY  WRITE 4242 00:2d:1235 0 EOF", on: Self.file) == nil)
        #expect(ProcLocks.exclusiveFlockHolder(in: "1: FLOCK  ADVISORY  READ 4242 00:2d:1234 0 EOF", on: Self.file) == nil)
        #expect(ProcLocks.exclusiveFlockHolder(in: "1: FLOCK  ADVISORY  WRITE abc 00:2d:1234 0 EOF", on: Self.file) == nil)
        #expect(ProcLocks.exclusiveFlockHolder(in: "", on: Self.file) == nil)
    }
}
