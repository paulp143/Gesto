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
        let before = try openDescriptorCount()
        for _ in 0..<100 {
            try source.start()
            source.stop()
        }
        let after = try openDescriptorCount()
        // Other suites run in parallel and open descriptors of their own, so the count may wobble by a
        // few (7 seen in CI). That noise does not grow with the cycle count; a leak does: even one
        // descriptor per cycle (3 here: two pipe ends and the thread's) adds 100 or more.
        #expect(after <= before + 20)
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
}
#endif
