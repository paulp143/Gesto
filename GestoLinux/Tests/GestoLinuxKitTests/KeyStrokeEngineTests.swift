import GestoCore
import Testing
@testable import GestoLinuxKit

/// Key strokes of the daemon (issue #282): a held trigger key draws with the mouse motion of all mice.
@Suite("KeyStrokeEngine")
struct KeyStrokeEngineTests {
    private static let f13 = TriggerKey(code: 67, label: "F9")!

    private static func engine(_ trigger: GestureTrigger) -> KeyStrokeEngine {
        KeyStrokeEngine(tracker: StrokeTracker(trigger: trigger))
    }

    private static func keyTrigger() -> GestureTrigger {
        GestureTrigger(key: f13)
    }

    private static func rel(_ dx: Int32, _ dy: Int32, second: Int = 0) -> [InputEvent] {
        var events: [InputEvent] = []
        if dx != 0 { events.append(InputEvent(type: EventType.rel, code: EventCode.relX, value: dx, seconds: second, microseconds: 0)) }
        if dy != 0 { events.append(InputEvent(type: EventType.rel, code: EventCode.relY, value: dy, seconds: second, microseconds: 0)) }
        return events
    }

    private static func frame(_ events: [InputEvent], second: Int = 0) -> [InputEvent] {
        events + [.synReport(seconds: second, microseconds: 0)]
    }

    private static func keyDown() -> TriggerKeyInput {
        .keyDown(code: 67, modifiers: [], isRepeat: false)
    }

    @Test func downThenMotionDelivers() {
        var engine = Self.engine(Self.keyTrigger())
        let result0 = engine.handle(Self.keyDown(), timestamp: 0)
        #expect(result0 == nil)
        #expect(engine.isStrokeActive)
        for step in 1...9 {
            _ = engine.observe(Self.frame(Self.rel(0, 20, second: step), second: step))
        }
        let result1 = engine.handle(.keyUp(code: 67), timestamp: 10)
        #expect(result1 == .gesture(Gesture(.down)))
        #expect(!engine.isStrokeActive)
    }

    @Test func motionFromTwoMiceAddsUp() {
        var engine = Self.engine(Self.keyTrigger())
        _ = engine.handle(Self.keyDown(), timestamp: 0)
        for step in 1...9 {
            _ = engine.observe(Self.frame(Self.rel(0, 10, second: step), second: step))
            _ = engine.observe(Self.frame(Self.rel(0, 10, second: step), second: step))
        }
        let result2 = engine.handle(.keyUp(code: 67), timestamp: 10)
        #expect(result2 == .gesture(Gesture(.down)))
    }

    @Test func buttonDownCancels() {
        var engine = Self.engine(Self.keyTrigger())
        _ = engine.handle(Self.keyDown(), timestamp: 0)
        let end = engine.observe(Self.frame([InputEvent(type: EventType.key, code: EventCode.btnLeft, value: 1, seconds: 1, microseconds: 0)], second: 1))
        #expect(end == .withoutGesture)
        #expect(!engine.isStrokeActive)
    }

    @Test func tapRequestsReplayForKeyTrigger() {
        var engine = Self.engine(Self.keyTrigger())
        _ = engine.handle(Self.keyDown(), timestamp: 0)
        let result3 = engine.handle(.keyUp(code: 67), timestamp: 0.1)
        #expect(result3 == .replayTriggerKey)
    }

    @Test func modifierTriggerNeverReplays() throws {
        var engine = Self.engine(try #require(GestureTrigger(holding: [.control])))
        _ = engine.handle(.modifiersChanged([.control]), timestamp: 0)
        let result4 = engine.handle(.modifiersChanged([]), timestamp: 0.1)
        #expect(result4 == .withoutGesture)
    }

    @Test func progressAndTrailTicks() {
        var engine = Self.engine(Self.keyTrigger())
        _ = engine.handle(Self.keyDown(), timestamp: 0)
        let result5 = engine.takePressed()
        #expect(result5)
        let result6 = engine.takePressed()
        #expect(!result6)
        // Frames 20 ms apart, so the trail throttle (16 ms) lets a tick through.
        for step in 1...4 {
            _ = engine.observe(Self.frame(Self.rel(0, 25, second: step), second: step))
        }
        let result7 = engine.takeProgress()
        #expect(result7 != nil)
        let result8 = engine.takeTrailTick()
        #expect(result8)
    }
}
