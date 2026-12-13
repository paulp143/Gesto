import Foundation
import Testing
@testable import GestoCore

/// Triggers (issue #260): which button and modifiers start a stroke, and how a recorded trace
/// behaves under each of them. Recorded traces come from `Fixtures` (real pointer paths).
@Suite("Gesture triggers")
struct GestureTriggerTests {
    /// Events of a recorded trace as the platform delivers them: down at the first point, drags
    /// in between, up at the last point. Every event carries `modifiers`.
    static func events(
        _ points: [GesturePoint],
        button: PointerButton,
        modifiers: PointerModifiers = []
    ) -> [PointerEvent] {
        points.enumerated().map { index, point in
            let phase: PointerEvent.Phase = index == 0 ? .down : (index == points.count - 1 ? .up : .dragged)
            return PointerEvent(phase, button: button, at: point, modifiers: modifiers)
        }
    }

    /// Feeds `events` to a fresh tracker and returns the decision of the last event.
    static func lastDecision(_ events: [PointerEvent], trigger: GestureTrigger) -> StrokeDecision {
        var tracker = StrokeTracker(trigger: trigger)
        var decision = StrokeDecision.passThrough
        for event in events {
            decision = tracker.handle(event)
        }
        return decision
    }

    @Test func presetIdentifiersAreStable() {
        #expect(GestureTrigger.presets.map(\.presetIdentifier) == [
            "secondaryButtonDrag",
            "middleButtonDrag",
            "optionPrimaryButtonDrag",
            "controlPrimaryButtonDrag",
            "shiftPrimaryButtonDrag",
        ])
    }

    @Test(arguments: GestureTrigger.presets)
    func presetIdentifierRoundTrips(trigger: GestureTrigger) throws {
        let identifier = try #require(trigger.presetIdentifier)
        #expect(GestureTrigger(presetIdentifier: identifier) == trigger)
    }

    @Test func buttonAndRequiredModifiersPerTrigger() {
        #expect(GestureTrigger.secondaryButtonDrag.button == .secondary)
        #expect(GestureTrigger.secondaryButtonDrag.requiredModifiers == nil)
        #expect(GestureTrigger.middleButtonDrag.button == .middle)
        #expect(GestureTrigger.middleButtonDrag.requiredModifiers == nil)
        #expect(GestureTrigger.optionPrimaryButtonDrag.button == .primary)
        #expect(GestureTrigger.optionPrimaryButtonDrag.requiredModifiers == [.option])
        #expect(GestureTrigger.controlPrimaryButtonDrag.button == .primary)
        #expect(GestureTrigger.controlPrimaryButtonDrag.requiredModifiers == [.control])
        #expect(GestureTrigger.shiftPrimaryButtonDrag.button == .primary)
        #expect(GestureTrigger.shiftPrimaryButtonDrag.requiredModifiers == [.shift])
    }

    @Test func secondaryDownIgnoresModifiers() {
        let trigger = GestureTrigger.secondaryButtonDrag
        #expect(trigger.matches(PointerEvent(.down, button: .secondary, at: GesturePoint(x: 0, y: 0, timestamp: 0))))
        #expect(trigger.matches(PointerEvent(.down, button: .secondary, at: GesturePoint(x: 0, y: 0, timestamp: 0), modifiers: [.option, .shift])))
    }

    @Test func modifierDownNeedsExactlyTheRequiredModifiers() {
        let trigger = GestureTrigger.optionPrimaryButtonDrag
        let point = GesturePoint(x: 0, y: 0, timestamp: 0)
        #expect(trigger.matches(PointerEvent(.down, button: .primary, at: point, modifiers: [.option])))
        #expect(!trigger.matches(PointerEvent(.down, button: .primary, at: point)))
        #expect(!trigger.matches(PointerEvent(.down, button: .primary, at: point, modifiers: [.control])))
        #expect(!trigger.matches(PointerEvent(.down, button: .primary, at: point, modifiers: [.option, .shift])))
    }

    @Test func dragAndUpMatchByButtonOnly() {
        let trigger = GestureTrigger.shiftPrimaryButtonDrag
        let point = GesturePoint(x: 0, y: 0, timestamp: 0)
        #expect(trigger.matches(PointerEvent(.dragged, button: .primary, at: point)))
        #expect(trigger.matches(PointerEvent(.up, button: .primary, at: point)))
        #expect(!trigger.matches(PointerEvent(.dragged, button: .secondary, at: point)))
        #expect(!trigger.matches(PointerEvent(.up, button: .middle, at: point)))
    }

    /// The same recorded stroke (`right`, expected → ) must be delivered under every trigger, with
    /// the trigger's own button and modifiers.
    @Test(arguments: GestureTrigger.presets)
    func recordedStrokeIsDeliveredUnderEveryTrigger(trigger: GestureTrigger) throws {
        let fixture = try Fixtures.load("right")
        let expected = GestureRecognizer.recognize(fixture.points)
        try #require(!expected.isEmpty)
        let input = Self.events(fixture.points, button: try #require(trigger.button), modifiers: trigger.requiredModifiers ?? [])
        #expect(Self.lastDecision(input, trigger: trigger) == .deliver(expected))
    }

    @Test(arguments: [
        ("up_left", GestureTrigger.optionPrimaryButtonDrag),
        ("up_right", GestureTrigger.controlPrimaryButtonDrag),
        ("down_right", GestureTrigger.shiftPrimaryButtonDrag),
        ("left", GestureTrigger.middleButtonDrag),
    ])
    func otherRecordedStrokesAreDeliveredUnderModifierAndMiddleTriggers(name: String, trigger: GestureTrigger) throws {
        let fixture = try Fixtures.load(name)
        let expected = GestureRecognizer.recognize(fixture.points)
        try #require(!expected.isEmpty)
        let input = Self.events(fixture.points, button: try #require(trigger.button), modifiers: trigger.requiredModifiers ?? [])
        #expect(Self.lastDecision(input, trigger: trigger) == .deliver(expected))
    }

    @Test func recordedStrokeWithoutTheRequiredModifierPassesThrough() throws {
        let fixture = try Fixtures.load("right")
        let trigger = GestureTrigger.optionPrimaryButtonDrag
        var tracker = StrokeTracker(trigger: trigger)
        let points = fixture.points
        let down = PointerEvent(.down, button: .primary, at: points[0])
        #expect(tracker.handle(down) == .passThrough)
        #expect(!tracker.isStrokeActive)
        for point in points.dropFirst().dropLast() {
            #expect(tracker.handle(PointerEvent(.dragged, button: .primary, at: point)) == .passThrough)
        }
        let up = PointerEvent(.up, button: .primary, at: points[points.count - 1])
        #expect(tracker.handle(up) == .passThrough)
    }

    @Test func recordedStrokeWithAnotherButtonPassesThrough() throws {
        let fixture = try Fixtures.load("right")
        for trigger in GestureTrigger.presets {
            let otherButton: PointerButton = trigger.button == .secondary ? .primary : .secondary
            let input = Self.events(fixture.points, button: otherButton, modifiers: trigger.requiredModifiers ?? [])
            #expect(Self.lastDecision(input, trigger: trigger) == .passThrough, "\(trigger.presetIdentifier ?? "")")
        }
    }

    @Test func modifierReleasedMidStrokeStillDelivers() throws {
        let fixture = try Fixtures.load("right")
        let expected = GestureRecognizer.recognize(fixture.points)
        try #require(!expected.isEmpty)
        let trigger = GestureTrigger.optionPrimaryButtonDrag
        var input = Self.events(fixture.points, button: .primary, modifiers: [.option])
        // The user lets go of ⌥ after the down: drags and up carry no modifier, the stroke still counts.
        for index in input.indices.dropFirst() {
            input[index].modifiers = []
        }
        #expect(Self.lastDecision(input, trigger: trigger) == .deliver(expected))
    }

    @Test func plainClickReplaysForEveryTrigger() throws {
        for trigger in GestureTrigger.presets {
            let point = GesturePoint(x: 40, y: 50, timestamp: 0)
            let modifiers = trigger.requiredModifiers ?? []
            let button = try #require(trigger.button)
            var tracker = StrokeTracker(trigger: trigger)
            #expect(tracker.handle(PointerEvent(.down, button: button, at: point, modifiers: modifiers)) == .suppress)
            let up = PointerEvent(.up, button: button, at: GesturePoint(x: 41, y: 50, timestamp: 0.1), modifiers: modifiers)
            #expect(tracker.handle(up) == .replayClick(at: point), "\(trigger.presetIdentifier ?? "")")
        }
    }

    @Test func plainLeftClickWithoutModifierPassesThroughForModifierTriggers() {
        var tracker = StrokeTracker(trigger: .controlPrimaryButtonDrag)
        let point = GesturePoint(x: 40, y: 50, timestamp: 0)
        #expect(tracker.handle(PointerEvent(.down, button: .primary, at: point)) == .passThrough)
        #expect(tracker.handle(PointerEvent(.up, button: .primary, at: point)) == .passThrough)
        #expect(!tracker.isStrokeActive)
    }

    /// Issue #260: the up of a ⇧+left stroke was lost. A later plain left down must not leave the old stroke
    /// running; it passes through and the stroke is gone.
    @Test func plainLeftDownDiscardsAStaleModifierStroke() throws {
        let trigger = GestureTrigger.shiftPrimaryButtonDrag
        var tracker = StrokeTracker(trigger: trigger)
        _ = tracker.handle(PointerEvent(.down, button: .primary, at: GesturePoint(x: 0, y: 0, timestamp: 0), modifiers: [.shift]))
        _ = tracker.handle(PointerEvent(.dragged, button: .primary, at: GesturePoint(x: 300, y: 0, timestamp: 0.01), modifiers: [.shift]))
        #expect(tracker.isStrokeActive)

        let plainDown = PointerEvent(.down, button: .primary, at: GesturePoint(x: 310, y: 0, timestamp: 0.02))
        #expect(tracker.handle(plainDown) == .passThrough)
        #expect(!tracker.isStrokeActive)
        #expect(tracker.handle(PointerEvent(.dragged, button: .primary, at: GesturePoint(x: 400, y: 0, timestamp: 0.03))) == .passThrough)
    }

    @Test func lostUpStartsANewStrokeForModifierTriggers() throws {
        let fixture = try Fixtures.load("right")
        let expected = GestureRecognizer.recognize(fixture.points)
        try #require(!expected.isEmpty)
        let trigger = GestureTrigger.shiftPrimaryButtonDrag
        var tracker = StrokeTracker(trigger: trigger)
        // A first stroke whose up never arrives, then a complete second one.
        _ = tracker.handle(PointerEvent(.down, button: .primary, at: GesturePoint(x: 0, y: 0, timestamp: 0), modifiers: [.shift]))
        _ = tracker.handle(PointerEvent(.dragged, button: .primary, at: GesturePoint(x: 300, y: 0, timestamp: 0.01), modifiers: [.shift]))
        var decision = StrokeDecision.passThrough
        for event in Self.events(fixture.points, button: .primary, modifiers: [.shift]) {
            decision = tracker.handle(event)
        }
        #expect(decision == .deliver(expected))
    }

    @Test func plainPrimaryButtonIsRefused() {
        #expect(GestureTrigger(button: .primary) == nil)
        #expect(GestureTrigger(button: .primary, modifiers: [.option]) != nil)
    }

    @Test func emptyModifierOnlyTriggerIsRefused() {
        #expect(GestureTrigger(holding: []) == nil)
        #expect(GestureTrigger(holding: [.control, .option]) != nil)
    }

    @Test func sideButtonMatchesOnlyItsNumber() throws {
        let trigger = try #require(GestureTrigger(button: .other(3)))
        let point = GesturePoint(x: 0, y: 0, timestamp: 0)
        #expect(trigger.matches(PointerEvent(.down, button: .other(3), at: point)))
        #expect(!trigger.matches(PointerEvent(.down, button: .other(4), at: point)))
        #expect(!trigger.matches(PointerEvent(.down, button: .middle, at: point)))
    }

    @Test func sideButtonOutsideTheValidRangeIsRefused() {
        #expect(GestureTrigger(button: .other(2)) == nil)
        #expect(GestureTrigger(button: .other(32)) == nil)
        #expect(GestureTrigger(button: .other(31)) != nil)
    }

    @Test func buttonWithoutModifiersIgnoresModifiers() {
        let point = GesturePoint(x: 0, y: 0, timestamp: 0)
        let event = PointerEvent(.down, button: .middle, at: point, modifiers: [.shift])
        #expect(GestureTrigger.middleButtonDrag.matches(event))
    }

    @Test func buttonWithModifiersNeedsExactSet() {
        let point = GesturePoint(x: 0, y: 0, timestamp: 0)
        let exact = PointerEvent(.down, button: .primary, at: point, modifiers: [.option])
        let extra = PointerEvent(.down, button: .primary, at: point, modifiers: [.option, .command])
        #expect(GestureTrigger.optionPrimaryButtonDrag.matches(exact))
        #expect(!GestureTrigger.optionPrimaryButtonDrag.matches(extra))
    }

    @Test func keyTriggersNeverMatchPointerEvents() throws {
        let key = try #require(TriggerKey(code: 105, label: "F13"))
        let trigger = GestureTrigger(key: key)
        let point = GesturePoint(x: 0, y: 0, timestamp: 0)
        for phase in PointerEvent.Phase.allCases {
            #expect(!trigger.matches(PointerEvent(phase, button: .secondary, at: point)))
        }
        #expect(trigger.button == nil)
        #expect(trigger.isKeyTrigger)
        #expect(trigger.presetIdentifier == nil)
    }

    @Test func replaysPressIsFalseOnlyForModifierTriggers() throws {
        let key = try #require(TriggerKey(code: 105, label: "F13"))
        #expect(GestureTrigger.secondaryButtonDrag.replaysPress)
        #expect(GestureTrigger(key: key).replaysPress)
        #expect(try #require(GestureTrigger(holding: [.control])).replaysPress == false)
    }

    @Test func recordedRightButtonEqualsPreset() throws {
        #expect(try #require(GestureTrigger(button: .secondary)) == .secondaryButtonDrag)
    }

    @Test func triggerKeyRejectsUnidentifiedCodeAndEmptyLabel() {
        #expect(TriggerKey(code: TriggerKeyInput.unidentifiedKeyCode, label: "?") == nil)
        #expect(TriggerKey(code: 105, label: "") == nil)
    }

    @Test func triggerKeyTruncatesLabel() throws {
        let long = String(repeating: "x", count: 40)
        let key = try #require(TriggerKey(code: 1, label: long))
        #expect(key.label.count == TriggerKey.maximumLabelLength)
    }
}
