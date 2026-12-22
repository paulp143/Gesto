#if os(Linux)
import Foundation
import Glibc
import GestoCore
import Testing
@testable import GestoLinuxSystem

@MainActor
@Suite("LinuxGestureInputSource")
struct LinuxGestureInputSourceTests {
    private static func source() -> LinuxGestureInputSource {
        LinuxGestureInputSource(
            configuration: RecognizerConfiguration(),
            grabsDevices: false,
            reportsProgress: false,
            log: { _ in },
            onStrokeProgress: { _ in },
            onStrokeEnd: { _ in }
        )
    }

    /// The block of the page in front (issue #336) is kept like the trigger and the tolerance: it is stored before the
    /// start, goes to a running reader once per change, and a reader that starts again gets it with its configuration.
    @Test func theBlockIsStoredBeforeTheStartAndSentOncePerChange() throws {
        let source = Self.source()
        #expect(!source.gesturesBlocked)
        source.setGesturesBlocked(true)
        #expect(source.gesturesBlocked)
        #expect(source.gesturesBlockedWriteCount == 0)
        try source.start()
        defer { source.stop() }
        source.setGesturesBlocked(true)
        #expect(source.gesturesBlockedWriteCount == 0)
        source.setGesturesBlocked(false)
        source.setGesturesBlocked(false)
        #expect(source.gesturesBlockedWriteCount == 1)
        source.setGesturesBlocked(true)
        #expect(source.gesturesBlockedWriteCount == 2)
    }

    @Test func theBlockSurvivesAStopAndANewStart() throws {
        let source = Self.source()
        try source.start()
        source.setGesturesBlocked(true)
        source.stop()
        #expect(source.gesturesBlocked)
        try source.start()
        defer { source.stop() }
        #expect(source.gesturesBlocked)
        // The new reader got it with its configuration: setting the same value again writes nothing.
        let writes = source.gesturesBlockedWriteCount
        source.setGesturesBlocked(true)
        #expect(source.gesturesBlockedWriteCount == writes)
        #expect(source.startedWithBlock == true)
    }

    @Test func stopBeforeStartIsANoOp() {
        let source = Self.source()
        source.stop()
        #expect(!source.isRunning)
    }

    @Test func startThenStopLeavesItNotRunning() throws {
        let source = Self.source()
        try source.start()
        #expect(source.isRunning)
        source.stop()
        #expect(!source.isRunning)
    }

    @Test func stopFinishesInTimeAndReportsIt() throws {
        let source = Self.source()
        try source.start()
        // `stop()` hides the 2 s timeout; this one reports it.
        #expect(source.stopAndReportTimeout())
        #expect(!source.isRunning)
    }

    /// Descriptors of this process that lead to the same socket as `descriptor`: the original and its duplicates.
    private static func references(to inode: ino_t) throws -> Int {
        try FileManager.default.contentsOfDirectory(atPath: "/proc/self/fd").compactMap { Int32($0) }.filter {
            var status = stat()
            return fstat($0, &status) == 0 && status.st_ino == inode && status.st_mode & S_IFMT == S_IFSOCK
        }.count
    }

    private static func socketEnd() throws -> (descriptor: Int32, peer: Int32, inode: ino_t) {
        var ends: [Int32] = [0, 0]
        try #require(socketpair(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0, &ends) == 0)
        var status = stat()
        try #require(fstat(ends[0], &status) == 0)
        return (ends[0], ends[1], status.st_ino)
    }

    private static func shellSource() -> LinuxGestureInputSource {
        LinuxGestureInputSource(
            configuration: RecognizerConfiguration(), grabsDevices: false, reportsProgress: false,
            modifierProbeKind: .shell, log: { _ in }, onStrokeProgress: { _ in }, onStrokeEnd: { _ in }
        )
    }

    /// Pause and resume, rights gone and back, and a change of the trigger keep the connection: every reader gets its
    /// own duplicate and closes only that.
    @Test func theProbeConnectionOutlivesTheReaders() async throws {
        let end = try Self.socketEnd()
        defer { _ = close(end.peer) }
        let source = Self.shellSource()
        source.setShellProbe(end.descriptor)
        #expect(try Self.references(to: end.inode) == 1)
        try source.start()
        #expect(try Self.references(to: end.inode) == 2)
        source.stop()
        #expect(try Self.references(to: end.inode) == 1)
        try source.start()
        source.setTrigger(try #require(GestureTrigger(button: .primary, modifiers: [.option])))
        source.setTrigger(.secondaryButtonDrag)
        #expect(try Self.references(to: end.inode) == 2)
        source.stop()
        for _ in 0..<100 {
            try source.start()
            source.stop()
        }
        #expect(try Self.references(to: end.inode) == 1)
        source.setShellProbe(nil)
        #expect(try Self.references(to: end.inode) == 0)
    }

    @Test func aConnectionThatArrivesWhileTheReaderRunsReachesIt() async throws {
        let first = try Self.socketEnd()
        let second = try Self.socketEnd()
        defer {
            _ = close(first.peer)
            _ = close(second.peer)
        }
        let source = Self.shellSource()
        try source.start()
        source.setShellProbe(first.descriptor)
        #expect(await eventually { (try? Self.references(to: first.inode)) == 2 })
        source.setShellProbe(second.descriptor)
        #expect(await eventually { (try? Self.references(to: first.inode)) == 0 })
        #expect(try Self.references(to: second.inode) == 2)
        source.setShellProbe(nil)
        #expect(await eventually { (try? Self.references(to: second.inode)) == 0 })
        source.stop()
    }

    @Test func aStoppedSourceKeepsTheConnectionUntilItGoesAway() throws {
        let end = try Self.socketEnd()
        defer { _ = close(end.peer) }
        var source: LinuxGestureInputSource? = Self.shellSource()
        source?.setShellProbe(end.descriptor)
        #expect(try Self.references(to: end.inode) == 1)
        source = nil
        #expect(source == nil)
        #expect(try Self.references(to: end.inode) == 0)
    }

    @Test func stoppingANeverStartedSourceReportsSuccess() {
        #expect(Self.source().stopAndReportTimeout())
    }

    @Test func repeatedStartAndStopDoesNotLeakDescriptors() throws {
        func openDescriptorCount() throws -> Int {
            try FileManager.default.contentsOfDirectory(atPath: "/proc/self/fd").count
        }
        let source = Self.source()
        // One warm-up cycle so lazily created descriptors (inotify, thread machinery) are counted once.
        try source.start()
        source.stop()
        // Other suites run in parallel and open descriptors of their own (the update tests start processes and
        // sockets), so one measurement may wobble by tens. That noise does not persist: a leak does, in every
        // attempt, because even one descriptor per cycle (3 here: two pipe ends and the thread's) adds 100 or more.
        // The test passes if any of up to five attempts stays within the margin.
        var smallestGrowth = Int.max
        for _ in 0..<5 {
            let before = try openDescriptorCount()
            for _ in 0..<100 {
                try source.start()
                source.stop()
            }
            smallestGrowth = min(smallestGrowth, try openDescriptorCount() - before)
            if smallestGrowth <= 20 { break }
        }
        #expect(smallestGrowth <= 20)
    }

    @Test(.enabled(if: access("/dev/uinput", W_OK) != 0, "only meaningful where /dev/uinput is not writable"))
    func grabbingWithoutUInputThrows() {
        let source = LinuxGestureInputSource(
            configuration: RecognizerConfiguration(), grabsDevices: true, reportsProgress: false,
            log: { _ in }, onStrokeProgress: { _ in }, onStrokeEnd: { _ in }
        )
        #expect(throws: GestureInputError.eventHookUnavailable) { try source.start() }
        #expect(!source.isRunning)
    }

    @Test func startIsIdempotent() throws {
        let source = Self.source()
        try source.start()
        try source.start()
        #expect(source.isRunning)
        source.stop()
        #expect(!source.isRunning)
    }

    // MARK: Runtime tolerance (issue #177)

    private static let strict = RecognizerConfiguration(minimumSegmentLength: 160)

    @Test func aConfigurationSetBeforeTheStartIsKeptAndNeedsNoWrite() {
        let source = Self.source()
        source.setRecognizerConfiguration(Self.strict)
        #expect(source.recognizerConfiguration == Self.strict)
        #expect(source.recognizerWriteCount == 0)
    }

    @Test func settingTheSameConfigurationChangesNothing() throws {
        let source = Self.source()
        try source.start()
        defer { source.stop() }
        source.setRecognizerConfiguration(RecognizerConfiguration())
        #expect(source.recognizerWriteCount == 0)
    }

    @Test func aNewConfigurationWhileRunningIsWrittenOnceAndNeverBlocks() throws {
        let source = Self.source()
        try source.start()
        source.setRecognizerConfiguration(Self.strict)
        source.setRecognizerConfiguration(Self.strict)
        #expect(source.recognizerWriteCount == 1)
        #expect(source.recognizerConfiguration == Self.strict)
        // The reader thread took it from the control pipe without hurting the stop path.
        #expect(source.stopAndReportTimeout())
        #expect(!source.isRunning)
    }

    @Test func manyChangesInARowNeverBlockTheCaller() throws {
        let source = Self.source()
        try source.start()
        // A slider drag can change the value many times; the pipe holds 64 KiB, a write is 8 bytes.
        for step in 1...2_000 {
            source.setRecognizerConfiguration(RecognizerConfiguration(minimumSegmentLength: Double(20 + step % 60)))
        }
        #expect(source.stopAndReportTimeout())
    }

    @Test func aRestartUsesTheLatestConfiguration() throws {
        let source = Self.source()
        try source.start()
        source.setRecognizerConfiguration(Self.strict)
        source.stop()
        try source.start()
        defer { source.stop() }
        #expect(source.recognizerConfiguration == Self.strict)
        #expect(source.isRunning)
    }

    @Test func setTriggerWritesOnce() throws {
        let source = Self.source()
        try source.start()
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        source.setTrigger(key)
        source.setTrigger(key)
        #expect(source.triggerWriteCount == 1)
        #expect(source.trigger == key)
        #expect(source.stopAndReportTimeout())
    }

    @Test func sendKeyInputWritesMessage() throws {
        let source = Self.source()
        try source.start()
        source.sendKeyInput(.keyUp(code: 67))
        #expect(source.keyInputWriteCount == 1)
        #expect(source.droppedKeyInputs == 0)
        #expect(source.stopAndReportTimeout())
    }
}
#endif
