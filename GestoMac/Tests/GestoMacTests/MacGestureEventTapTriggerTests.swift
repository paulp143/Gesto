import CoreGraphics
import GestoCore
import Testing

@MainActor
private final class TriggerGestureLog {
    var gestures: [Gesture] = []
}

private func triggerEvent(
    _ phase: PointerEvent.Phase,
    button: PointerButton = .primary,
    modifiers: PointerModifiers = [],
    x: Double = 100,
    y: Double = 100,
    t: Double = 0
) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: t), modifiers: modifiers)
}

/// A stroke that recognizes ↓ (same shape as the stroke-end tests), with `button` and `modifiers` on every event.
private func downStroke(button: PointerButton, modifiers: PointerModifiers) -> [PointerEvent] {
    var events = [triggerEvent(.down, button: button, modifiers: modifiers)]
    for index in 1..<10 {
        events.append(triggerEvent(.dragged, button: button, modifiers: modifiers, y: 100 + Double(index) * 20, t: Double(index) * 0.008))
    }
    events.append(triggerEvent(.up, button: button, modifiers: modifiers, y: 300, t: 0.08))
    return events
}

@MainActor
@Suite("Event tap triggers")
struct MacGestureEventTapTriggerTests {
    @Test("the default trigger is the right button")
    func defaultTrigger() {
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
        #expect(tap.triggers.first == .secondaryButtonDrag)
    }

    @Test("a modifier trigger delivers its stroke when the modifier is held")
    func modifierTriggerDelivers() {
        let log = TriggerGestureLog()
        let tap = MacGestureEventTap(trigger: .optionPrimaryButtonDrag, isGestureDialogFrontmost: { _ in false }, onGesture: { log.gestures.append($0) })
        for event in downStroke(button: .primary, modifiers: [.option]) {
            _ = tap.process(event)
        }
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test("a modifier trigger ignores a left stroke without its modifier")
    func modifierTriggerIgnoresPlainLeftStroke() {
        let log = TriggerGestureLog()
        let tap = MacGestureEventTap(trigger: .optionPrimaryButtonDrag, isGestureDialogFrontmost: { _ in false }, onGesture: { log.gestures.append($0) })
        let decisions = downStroke(button: .primary, modifiers: []).map { tap.process($0) }
        #expect(decisions.allSatisfy { $0 == .passThrough })
        #expect(log.gestures.isEmpty)
    }

    @Test("the middle trigger delivers a middle-button stroke and ignores the right button")
    func middleTrigger() {
        let log = TriggerGestureLog()
        let tap = MacGestureEventTap(trigger: .middleButtonDrag, isGestureDialogFrontmost: { _ in false }, onGesture: { log.gestures.append($0) })
        let rightDecisions = downStroke(button: .secondary, modifiers: []).map { tap.process($0) }
        #expect(rightDecisions.allSatisfy { $0 == .passThrough })
        for event in downStroke(button: .middle, modifiers: []) {
            _ = tap.process(event)
        }
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test("a plain modifier-click with no stroke is replayed with the trigger's modifier")
    func plainModifierClickIsReplayed() {
        let tap = MacGestureEventTap(trigger: .shiftPrimaryButtonDrag, isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
        #expect(tap.process(triggerEvent(.down, modifiers: [.shift], x: 40, y: 50)) == .suppress)
        let up = triggerEvent(.up, modifiers: [.shift], x: 41, y: 50, t: 0.1)
        #expect(tap.process(up) == .replayClick(at: GesturePoint(x: 40, y: 50, timestamp: 0)))
    }

    @Test("setTrigger changes the trigger when the tap is not running")
    func setTriggerWhileIdle() {
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
        #expect(tap.setTrigger(.controlPrimaryButtonDrag))
        #expect(tap.triggers.first == .controlPrimaryButtonDrag)
        #expect(tap.setTrigger(.controlPrimaryButtonDrag))
        #expect(tap.triggers.first == .controlPrimaryButtonDrag)
    }

    @Test("setTrigger drops an active stroke, so its release passes through")
    func setTriggerDropsActiveStroke() {
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
        #expect(tap.process(triggerEvent(.down, button: .secondary)) == .suppress)
        // Switch away and back: a stale stroke would now end as a click replay instead of passing through.
        tap.setTrigger(.middleButtonDrag)
        tap.setTrigger(.secondaryButtonDrag)
        #expect(tap.process(triggerEvent(.up, button: .secondary, t: 0.1)) == .passThrough)
    }

    @Test("a side-button trigger delivers its stroke and ignores the middle button")
    func sideButtonTriggerDelivers() throws {
        let log = TriggerGestureLog()
        let trigger = try #require(GestureTrigger(button: .other(3)))
        let tap = MacGestureEventTap(trigger: trigger, isGestureDialogFrontmost: { _ in false }, onGesture: { log.gestures.append($0) })
        let middle = downStroke(button: .middle, modifiers: []).map { tap.process($0) }
        #expect(middle.allSatisfy { $0 == .passThrough })
        for event in downStroke(button: .other(3), modifiers: []) {
            _ = tap.process(event)
        }
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test("a custom modifier-and-button trigger needs exactly its modifier set")
    func customModifierButtonTriggerNeedsExactSet() throws {
        let log = TriggerGestureLog()
        let trigger = try #require(GestureTrigger(button: .middle, modifiers: [.option, .command]))
        let tap = MacGestureEventTap(trigger: trigger, isGestureDialogFrontmost: { _ in false }, onGesture: { log.gestures.append($0) })
        let partial = downStroke(button: .middle, modifiers: [.option]).map { tap.process($0) }
        #expect(partial.allSatisfy { $0 == .passThrough })
        for event in downStroke(button: .middle, modifiers: [.option, .command]) {
            _ = tap.process(event)
        }
        #expect(log.gestures == [Gesture(.down)])
    }
}
