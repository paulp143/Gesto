import GestoCore
import Testing

/// Collects the gestures the tap delivers, on the main actor.
@MainActor
private final class GestureLog {
    var gestures: [Gesture] = []
}

private func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, t: Double = 0) -> PointerEvent {
    PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Right-going secondary-button stroke from (100, 100) to (300, 100): down, drags, up.
private func rightStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100 + Double(index) * 20, 100, t: Double(index) * 0.008))
    }
    events.append(event(.up, 300, 100, t: 0.08))
    return events
}

/// Upward secondary-button stroke from (500, 500) to (500, 300): down, drags, up.
/// Screen convention: decreasing `y` is `.up`.
private func upStroke() -> [PointerEvent] {
    var events = [event(.down, 500, 500)]
    for index in 1..<10 {
        events.append(event(.dragged, 500, 500 - Double(index) * 20, t: Double(index) * 0.008))
    }
    events.append(event(.up, 500, 300, t: 0.08))
    return events
}

/// Lost mouse-up handling at the tap level (issue #9). The tap has no mach port in unit tests,
/// so `recoverFromDisabledTap(timedOut:)` only resets the stroke state and does not touch Core
/// Graphics.
@MainActor
@Suite("Event tap lost mouse-up")
struct MacGestureEventTapLostUpTests {
    private func makeTap(_ log: GestureLog) -> MacGestureEventTap {
        MacGestureEventTap(isGestureDialogFrontmost: { _ in false }) { gesture in log.gestures.append(gesture) }
    }

    @discardableResult
    private func feed(_ events: [PointerEvent], into tap: MacGestureEventTap) -> StrokeDecision {
        var last: StrokeDecision = .passThrough
        for event in events { last = tap.process(event) }
        return last
    }

    /// Down and two drags to the right, no up.
    private func startedRightStroke() -> [PointerEvent] {
        [event(.down, 100, 100), event(.dragged, 150, 100), event(.dragged, 200, 100)]
    }

    @Test(arguments: [true, false])
    func disabledTapDiscardsActiveStroke(timedOut: Bool) {
        let log = GestureLog()
        let tap = makeTap(log)
        feed(startedRightStroke(), into: tap)
        tap.recoverFromDisabledTap(timedOut: timedOut)
        #expect(tap.process(event(.dragged, 250, 100)) == .passThrough)
        #expect(tap.process(event(.up, 300, 100)) == .passThrough)
        #expect(log.gestures.isEmpty)
    }

    /// The new stroke starts with its own down, so this passes without the reset in
    /// `recoverFromDisabledTap`. It only shows that delivery works normally after recovery.
    @Test func strokeAfterRecoveryIsDeliveredNormally() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed(startedRightStroke(), into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(feed(upStroke(), into: tap) == .deliver(Gesture(.up)))
        #expect(log.gestures == [Gesture(.up)])
    }

    /// A click held through a disabled tap: the up passes through and the click is lost,
    /// not replayed. Pins the documented trade-off; a lost context menu is confirmed on a Mac.
    @Test func recoveryDuringClickPassesUpThroughWithoutReplay() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed([event(.down, 100, 100)], into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(tap.process(event(.up, 100, 100)) == .passThrough)
        #expect(log.gestures.isEmpty)
    }

    @Test func downDuringActiveStrokeStartsNewStroke() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed(startedRightStroke(), into: tap)
        #expect(tap.process(event(.down, 500, 500)) == .suppress)
        #expect(feed(Array(upStroke().dropFirst()), into: tap) == .deliver(Gesture(.up)))
        #expect(log.gestures == [Gesture(.up)])
    }

    @Test func downDuringActiveStrokeThenClickReplaysAtNewDown() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed([event(.down, 100, 100), event(.dragged, 200, 100), event(.down, 500, 500)], into: tap)
        #expect(tap.process(event(.up, 500, 500)) == .replayClick(at: GesturePoint(x: 500, y: 500, timestamp: 0)))
        #expect(log.gestures.isEmpty)
    }

    @Test func recoveryWhileIdleKeepsDeliveryWorking() {
        let log = GestureLog()
        let tap = makeTap(log)
        tap.recoverFromDisabledTap(timedOut: false)
        tap.recoverFromDisabledTap(timedOut: true)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func orphanUpAfterRecoveryLeavesNoState() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed([event(.down, 100, 100), event(.dragged, 200, 100)], into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(tap.process(event(.up, 300, 100)) == .passThrough)
        #expect(feed([event(.down, 10, 10), event(.up, 10, 10)], into: tap)
            == .replayClick(at: GesturePoint(x: 10, y: 10, timestamp: 0)))
        #expect(log.gestures.isEmpty)
    }
}
