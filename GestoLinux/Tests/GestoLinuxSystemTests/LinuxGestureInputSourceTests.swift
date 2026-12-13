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
