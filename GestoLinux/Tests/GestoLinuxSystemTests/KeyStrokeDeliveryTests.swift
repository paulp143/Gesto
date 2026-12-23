#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

/// The end of a key or modifier stroke reaches the daemon at the release itself, not at the next mouse event. No
/// mouse moves in these tests; the container has none.
@MainActor
@Suite("Key stroke delivery")
struct KeyStrokeDeliveryTests {
    @MainActor
    private final class Ends {
        var all: [StrokeEnd] = []
    }

    private static func source(_ trigger: GestureTrigger, ends: Ends) throws -> LinuxGestureInputSource {
        let source = LinuxGestureInputSource(
            configuration: RecognizerConfiguration(),
            grabsDevices: false,
            reportsProgress: false,
            log: { _ in },
            onStrokeProgress: { _ in },
            onStrokeEnd: { ends.all.append($0) }
        )
        source.setTrigger(trigger)
        try source.start()
        return source
    }

    /// Waits a moment longer, so that an end that is delivered twice shows.
    private static func expect(_ expected: [StrokeEnd], in ends: Ends) async {
        #expect(await eventually { ends.all.count >= expected.count })
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(ends.all == expected)
    }

    @Test func aTappedKeyIsReplayedWithoutAMouseEvent() async throws {
        let ends = Ends()
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        let source = try Self.source(GestureTrigger(key: key), ends: ends)
        defer { source.stop() }
        source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: false))
        source.sendKeyInput(.keyUp(code: 67))
        await Self.expect([.replayTriggerKey], in: ends)
    }

    @Test func theReleaseOfModifiersEndsTheStrokeAtOnce() async throws {
        let ends = Ends()
        let source = try Self.source(try #require(GestureTrigger(holding: [.control, .option])), ends: ends)
        defer { source.stop() }
        source.sendKeyInput(.modifiersChanged([.control, .option]))
        source.sendKeyInput(.modifiersChanged([]))
        await Self.expect([.withoutGesture], in: ends)
    }

    /// The reader is held at its first log line, so the control pipe can fill up.
    @Test func aCancelThatDidNotFitIntoThePipeIsSentAgain() async throws {
        let ends = Ends()
        let gate = DispatchSemaphore(value: 0)
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        let source = LinuxGestureInputSource(
            configuration: RecognizerConfiguration(),
            grabsDevices: false,
            reportsProgress: false,
            log: { _ in
                gate.wait()
                gate.signal()
            },
            onStrokeProgress: { _ in },
            onStrokeEnd: { ends.all.append($0) }
        )
        source.setTrigger(GestureTrigger(key: key))
        try source.start()
        defer { source.stop() }
        source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: false))
        for _ in 0..<100_000 where source.droppedKeyInputs == 0 {
            source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: true))
        }
        #expect(source.droppedKeyInputs > 0)
        source.cancelKeyStroke()
        gate.signal()
        #expect(await eventually {
            source.setTrigger(GestureTrigger(key: key))
            return !ends.all.isEmpty
        })
        await Self.expect([.withoutGesture], in: ends)
    }

    @Test func aNewTriggerEndsAHeldStrokeAtOnce() async throws {
        let ends = Ends()
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        let source = try Self.source(GestureTrigger(key: key), ends: ends)
        defer { source.stop() }
        source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: false))
        source.setTrigger(.secondaryButtonDrag)
        await Self.expect([.withoutGesture], in: ends)
    }
}
#endif
