import Testing
@testable import GestoCore

@Suite("GestureCapture")
struct GestureCaptureTests {
    private func point(_ x: Double, _ y: Double, _ t: Double = 0) -> GesturePoint {
        GesturePoint(x: x, y: y, timestamp: t)
    }

    /// Feeds a right-button stroke through a real tracker and returns the capture of its `up`
    /// (and whether any earlier event already produced one).
    private func capture(of points: [(Double, Double)]) -> (final: GestureCapture?, early: [GestureCapture]) {
        var tracker = StrokeTracker(trigger: .secondaryButtonDrag)
        var early: [GestureCapture] = []
        var final: GestureCapture?
        for (index, p) in points.enumerated() {
            let phase: PointerEvent.Phase = index == 0 ? .down : (index == points.count - 1 ? .up : .dragged)
            let event = PointerEvent(phase, button: .secondary, at: point(p.0, p.1, Double(index) * 0.01))
            let outcome = tracker.handleWithFeedback(event)
            let result = GestureCapture(stroke: outcome, phase: phase)
            if phase == .up { final = result } else if let result { early.append(result) }
        }
        return (final, early)
    }

    @Test func aRightStrokeIsAGesture() {
        let result = capture(of: [(100, 100), (150, 100), (200, 100), (300, 100)])
        #expect(result.final == .gesture(Gesture(.right)))
        #expect(result.early.isEmpty)
    }

    @Test func aTwoDirectionStrokeKeepsBothDirections() {
        let result = capture(of: [(100, 100), (200, 100), (300, 100), (300, 200), (300, 300)])
        #expect(result.final == .gesture(Gesture(.right, .down)))
    }

    @Test func aClickIsAClick() {
        let result = capture(of: [(100, 100), (100, 100)])
        #expect(result.final == .click)
        #expect(result.early.isEmpty)
    }

    @Test func aStrokeWithTooManyDirectionsOverflows() {
        // A zigzag of 9 alternating directions (the maximum is 8).
        var points: [(Double, Double)] = [(100, 100)]
        var x = 100.0
        var y = 100.0
        for index in 0..<9 {
            if index % 2 == 0 { x += index % 4 == 0 ? 100 : -100 } else { y += index % 4 == 1 ? 100 : -100 }
            points.append((x, y))
        }
        points.append((x, y))
        let result = capture(of: points)
        #expect(result.final == .overflow)
        #expect(result.early.isEmpty)
    }

    @Test func dragsAndDownsProduceNothing() {
        var tracker = StrokeTracker(trigger: .secondaryButtonDrag)
        let down = tracker.handleWithFeedback(PointerEvent(.down, button: .secondary, at: point(100, 100)))
        #expect(GestureCapture(stroke: down, phase: .down) == nil)
        let drag = tracker.handleWithFeedback(PointerEvent(.dragged, button: .secondary, at: point(200, 100)))
        #expect(GestureCapture(stroke: drag, phase: .dragged) == nil)
        // A second down while a stroke is active (lost up) is not a capture either.
        let again = tracker.handleWithFeedback(PointerEvent(.down, button: .secondary, at: point(300, 300)))
        #expect(GestureCapture(stroke: again, phase: .down) == nil)
    }

    @Test func otherButtonsProduceNothing() {
        var tracker = StrokeTracker(trigger: .secondaryButtonDrag)
        let outcome = tracker.handleWithFeedback(PointerEvent(.up, button: .primary, at: point(1, 1)))
        #expect(GestureCapture(stroke: outcome, phase: .up) == nil)
    }

    @Test func aDiscardedFeedbackOnANonUpEventIsNoOverflow() {
        let outcome = StrokeOutcome(decision: .suppress, feedback: .end(.discarded))
        #expect(GestureCapture(stroke: outcome, phase: .down) == nil)
        #expect(GestureCapture(stroke: outcome, phase: .dragged) == nil)
        #expect(GestureCapture(stroke: outcome, phase: .up) == .overflow)
    }

    @Test func anEmptyDeliveredGestureIsIgnored() {
        let outcome = StrokeOutcome(decision: .deliver(.empty), feedback: .none)
        #expect(GestureCapture(stroke: outcome, phase: .up) == nil)
    }

    @Test func endsStrokeInitializerMatchesPhaseInitializer() {
        let outcomes: [StrokeOutcome] = [
            StrokeOutcome(decision: .passThrough, feedback: .none),
            StrokeOutcome(decision: .suppress, feedback: .end(.discarded)),
            StrokeOutcome(decision: .replayClick(at: point(0, 0)), feedback: .none),
            StrokeOutcome(decision: .deliver(Gesture(.right)), feedback: .end(.recognized(Gesture(.right)))),
        ]
        for outcome in outcomes {
            #expect(GestureCapture(stroke: outcome, endsStroke: true) == GestureCapture(stroke: outcome, phase: .up))
            #expect(GestureCapture(stroke: outcome, endsStroke: false) == GestureCapture(stroke: outcome, phase: .dragged))
        }
    }
}
