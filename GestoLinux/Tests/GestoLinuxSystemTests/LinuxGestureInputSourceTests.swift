#if os(Linux)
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
            log: { _ in },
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
