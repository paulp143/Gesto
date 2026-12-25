import CoreGraphics
import GestoCore
import Testing

@MainActor
private final class StrokeEndCounter {
    var count = 0
}

private func pointerEvent(
    _ phase: PointerEvent.Phase,
    button: PointerButton = .secondary,
    x: Double = 100,
    y: Double = 100,
    t: Double = 0
) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// A stroke that recognizes ↓ (same shape as the trigger-press tests).
private func downStroke() -> [PointerEvent] {
    var events = [pointerEvent(.down, x: 100, y: 100)]
    for index in 1..<10 {
        events.append(pointerEvent(.dragged, x: 100, y: 100 + Double(index) * 20, t: Double(index) * 0.008))
    }
    events.append(pointerEvent(.up, x: 100, y: 300, t: 0.08))
    return events
}

/// A zigzag right-down-right-down… stroke with more directions than the recognizer allows.
private func overflowingStroke() -> [PointerEvent] {
    var events = [pointerEvent(.down, x: 100, y: 100)]
    var x = 100.0
    var y = 100.0
    for index in 1...12 {
        if index % 2 == 1 { x += 40 } else { y += 40 }
        events.append(pointerEvent(.dragged, x: x, y: y, t: Double(index) * 0.008))
    }
    events.append(pointerEvent(.up, x: x, y: y, t: 0.2))
    return events
}

@MainActor
@Suite("Event tap stroke end")
struct MacGestureEventTapStrokeEndTests {
    @Test("a plain right click reports once")
    func plainClickReportsOnce() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        _ = tap.process(pointerEvent(.down))
        _ = tap.process(pointerEvent(.up, t: 0.01))
        #expect(counter.count == 1)
    }

    @Test("a recognized gesture does not report")
    func recognizedGestureDoesNotReport() {
        let counter = StrokeEndCounter()
        let gestures = StrokeEndCounter()
        let tap = MacGestureEventTap(
            isGestureDialogFrontmost: { _ in false },
            onStrokeWithoutGesture: { counter.count += 1 },
            onGesture: { _ in gestures.count += 1 }
        )
        for event in downStroke() {
            _ = tap.process(event)
        }
        #expect(gestures.count == 1)
        #expect(counter.count == 0)
    }

    @Test("an overflowed stroke reports once")
    func overflowedStrokeReportsOnce() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        for event in overflowingStroke() {
            _ = tap.process(event)
        }
        #expect(counter.count == 1)
    }

    @Test("a captured stroke reports once")
    func capturedStrokeReportsOnce() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        tap.beginCapture { _ in }
        for event in downStroke() {
            _ = tap.process(event)
        }
        #expect(counter.count == 1)
    }

    @Test("a gesture that opens the menu reports once")
    func menuOpeningGestureReportsOnce() {
        let counter = StrokeEndCounter()
        let gestures = StrokeEndCounter()
        let tap = MacGestureEventTap(
            opensMenu: { _ in true },
            isGestureDialogFrontmost: { _ in false },
            onStrokeWithoutGesture: { counter.count += 1 },
            onGesture: { _ in gestures.count += 1 }
        )
        for event in downStroke() {
            _ = tap.process(event)
        }
        #expect(counter.count == 1)
        #expect(gestures.count == 0)
    }

    @Test("drag and down do not report")
    func dragAndDownDoNotReport() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        _ = tap.process(pointerEvent(.down))
        _ = tap.process(pointerEvent(.dragged, y: 140, t: 0.01))
        #expect(counter.count == 0)
    }

    @Test("recoverFromDisabledTap reports stroke end")
    func recoverFromDisabledTapReportsStrokeEnd() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        _ = tap.process(pointerEvent(.down))
        _ = tap.process(pointerEvent(.dragged, y: 140, t: 0.01))
        tap.recoverFromDisabledTap(timedOut: false)
        #expect(counter.count == 1)
    }

    @Test("stop without an active tap is a no-op")
    func stopWithoutActiveTapDoesNotReport() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        tap.stop()
        #expect(counter.count == 0)
    }

    @Test("a captured plain click reports once")
    func capturedPlainClickReportsOnce() {
        let counter = StrokeEndCounter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onStrokeWithoutGesture: { counter.count += 1 }, onGesture: { _ in })
        tap.beginCapture { _ in }
        _ = tap.process(pointerEvent(.down))
        _ = tap.process(pointerEvent(.up, t: 0.01))
        #expect(counter.count == 1)
    }
}
