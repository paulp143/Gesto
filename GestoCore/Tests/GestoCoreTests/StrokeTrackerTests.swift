import Testing
@testable import GestoCore

/// Pointer event of the given button at (x, y). Timestamp defaults to 0.
private func event(
    _ phase: PointerEvent.Phase, _ x: Double, _ y: Double,
    t: Double = 0, button: PointerButton = .secondary
) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Secondary-button stroke along a polyline: down at the first point, drags in between,
/// up at the last point. `steps` interpolated points per leg, 8 ms apart.
private func stroke(_ waypoints: [(Double, Double)], steps: Int = 10) -> [PointerEvent] {
    var points: [GesturePoint] = []
    for leg in 0..<(waypoints.count - 1) {
        let (ax, ay) = waypoints[leg]
        let (bx, by) = waypoints[leg + 1]
        for step in 0..<steps {
            let t = Double(step) / Double(steps)
            points.append(GesturePoint(x: ax + (bx - ax) * t, y: ay + (by - ay) * t, timestamp: Double(points.count) * 0.008))
        }
    }
    let (lx, ly) = waypoints[waypoints.count - 1]
    points.append(GesturePoint(x: lx, y: ly, timestamp: Double(points.count) * 0.008))
    return points.enumerated().map { index, point in
        let phase: PointerEvent.Phase = index == 0 ? .down : (index == points.count - 1 ? .up : .dragged)
        return PointerEvent(phase, button: .secondary, at: point)
    }
}

/// Feeds all events and returns every decision.
private func run(_ events: [PointerEvent], on tracker: inout StrokeTracker) -> [StrokeDecision] {
    events.map { tracker.handle($0) }
}

@Suite("StrokeTracker")
struct StrokeTrackerTests {
    @Test func downStartsStroke() {
        var tracker = StrokeTracker()
        #expect(tracker.handle(event(.down, 0, 0)) == .suppress)
        #expect(tracker.isStrokeActive)
    }

    @Test func dragsDuringStrokeAreSuppressed() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        #expect(tracker.handle(event(.dragged, 5, 0)) == .suppress)
        #expect(tracker.handle(event(.dragged, 50, 0)) == .suppress)
    }

    @Test func straightRightDelivers() {
        var tracker = StrokeTracker()
        let decisions = run(stroke([(0, 0), (100, 0)]), on: &tracker)
        #expect(decisions.last == .deliver(Gesture(.right)))
        #expect(decisions.dropLast().allSatisfy { $0 == .suppress })
        #expect(!tracker.isStrokeActive)
    }

    @Test func rightThenDownDelivers() {
        var tracker = StrokeTracker()
        let decisions = run(stroke([(0, 0), (100, 0), (100, 100)]), on: &tracker)
        #expect(decisions.last == .deliver(Gesture(.right, .down)))
    }

    @Test func plainClickReplaysAtDownPoint() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 50, 60, t: 1))
        let decision = tracker.handle(event(.up, 50, 60, t: 1.1))
        #expect(decision == .replayClick(at: GesturePoint(x: 50, y: 60, timestamp: 1)))
    }

    @Test func smallWobbleReplays() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 50, 60))
        _ = tracker.handle(event(.dragged, 60, 60))
        let decision = tracker.handle(event(.up, 65, 60))
        #expect(decision == .replayClick(at: GesturePoint(x: 50, y: 60, timestamp: 0)))
    }

    @Test func clickRadiusBoundaryIsInclusive() {
        var inclusive = StrokeTracker()
        _ = inclusive.handle(event(.down, 0, 0))
        #expect(inclusive.handle(event(.up, 20, 0)) == .deliver(Gesture(.right)))

        var belowBoundary = StrokeTracker()
        _ = belowBoundary.handle(event(.down, 0, 0))
        #expect(belowBoundary.handle(event(.up, 19.99, 0)) == .replayClick(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
    }

    @Test func overflowIsSuppressedNotReplayed() {
        var tracker = StrokeTracker(configuration: RecognizerConfiguration(maximumDirections: 2))
        let decisions = run(stroke([(0, 0), (50, 0), (50, 50), (100, 50)]), on: &tracker)
        #expect(decisions.last == .suppress)
    }

    @Test func primaryButtonPassesThrough() {
        var idle = StrokeTracker()
        #expect(idle.handle(event(.down, 0, 0, button: .primary)) == .passThrough)
        #expect(idle.handle(event(.dragged, 10, 0, button: .primary)) == .passThrough)
        #expect(idle.handle(event(.up, 10, 0, button: .primary)) == .passThrough)
        #expect(!idle.isStrokeActive)

        var active = StrokeTracker()
        _ = active.handle(event(.down, 0, 0))
        #expect(active.handle(event(.down, 5, 5, button: .primary)) == .passThrough)
        #expect(active.handle(event(.dragged, 50, 5, button: .primary)) == .passThrough)
        #expect(active.handle(event(.up, 50, 5, button: .primary)) == .passThrough)
        _ = active.handle(event(.dragged, 100, 0))
        #expect(active.handle(event(.up, 100, 0)) == .deliver(Gesture(.right)))
    }

    @Test func otherButtonPassesThrough() {
        var tracker = StrokeTracker()
        #expect(tracker.handle(event(.down, 0, 0, button: .other(3))) == .passThrough)
    }

    @Test func strayDragAndUpPassThrough() {
        var tracker = StrokeTracker()
        #expect(tracker.handle(event(.dragged, 10, 10)) == .passThrough)
        #expect(tracker.handle(event(.up, 10, 10)) == .passThrough)
    }

    @Test func secondDownRestartsStroke() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        _ = tracker.handle(event(.dragged, 100, 0))
        #expect(tracker.handle(event(.down, 500, 500)) == .suppress)
        _ = tracker.handle(event(.dragged, 500, 400))
        #expect(tracker.handle(event(.up, 500, 400)) == .deliver(Gesture(.up)))
    }

    @Test func cancelDiscardsStroke() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        _ = tracker.handle(event(.dragged, 100, 0))
        tracker.cancel()
        #expect(!tracker.isStrokeActive)
        #expect(tracker.handle(event(.up, 100, 0)) == .passThrough)
    }

    @Test func consecutiveStrokesAreIndependent() {
        var tracker = StrokeTracker()
        let first = run(stroke([(0, 0), (100, 0)]), on: &tracker)
        #expect(first.last == .deliver(Gesture(.right)))
        _ = tracker.handle(event(.down, 10, 10))
        #expect(tracker.handle(event(.up, 10, 10)) == .replayClick(at: GesturePoint(x: 10, y: 10, timestamp: 0)))
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity])
    func nonFiniteDownPassesThrough(value: Double) {
        var tracker = StrokeTracker()
        #expect(tracker.handle(event(.down, value, 0)) == .passThrough)
        #expect(!tracker.isStrokeActive)
    }

    @Test func downAfterDownReplaysAtSecondDown() {
        // A second down during an active stroke restarts it. A plain click that follows must
        // replay at the second down point, so the radius flag must not carry over.
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        _ = tracker.handle(event(.dragged, 100, 0))
        _ = tracker.handle(event(.down, 500, 500))
        #expect(tracker.handle(event(.up, 500, 500)) == .replayClick(at: GesturePoint(x: 500, y: 500, timestamp: 0)))
    }

    @Test func upOutsideRadiusWithoutDragDelivers() {
        // The up sample alone moves past the click radius, so the stroke is a gesture, not a click.
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        #expect(tracker.handle(event(.up, 100, 0)) == .deliver(Gesture(.right)))
    }

    @Test func customMinimumLengthReplays() {
        var tracker = StrokeTracker(configuration: RecognizerConfiguration(minimumSegmentLength: 50))
        _ = tracker.handle(event(.down, 0, 0))
        #expect(tracker.handle(event(.up, 40, 0)) == .replayClick(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
    }

    @Test func defaultsExposed() {
        #expect(StrokeTracker().trigger == .secondaryButtonDrag)
        #expect(StrokeTracker().configuration == .default)
    }

    // MARK: Runtime configuration (issue #177)

    private static let strictConfiguration = RecognizerConfiguration(minimumSegmentLength: 40)

    /// A 30-point drag to the right: a gesture with the default 20, a plain click with 40.
    private func shortRightStroke(on tracker: inout StrokeTracker) -> StrokeDecision {
        _ = tracker.handle(event(.down, 0, 0))
        _ = tracker.handle(event(.dragged, 30, 0, t: 0.008))
        return tracker.handle(event(.up, 30, 0, t: 0.016))
    }

    @Test func setConfigurationWhileIdleAppliesAtOnce() {
        var tracker = StrokeTracker()
        tracker.setConfiguration(Self.strictConfiguration)
        #expect(tracker.configuration == Self.strictConfiguration)
        #expect(shortRightStroke(on: &tracker) == .replayClick(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
    }

    @Test func setConfigurationDuringAStrokeWaitsForTheNextDown() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        tracker.setConfiguration(Self.strictConfiguration)
        // The active stroke keeps its click radius of 20.
        #expect(tracker.configuration == .default)
        _ = tracker.handle(event(.dragged, 30, 0, t: 0.008))
        #expect(tracker.isStrokeVisible)
        #expect(tracker.handle(event(.up, 30, 0, t: 0.016)) == .deliver(Gesture(.right)))
        // The next stroke uses the new value.
        #expect(tracker.configuration == Self.strictConfiguration)
        #expect(shortRightStroke(on: &tracker) == .replayClick(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
    }

    @Test func settingBackTheCurrentConfigurationDuringAStrokeClearsThePending() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        tracker.setConfiguration(Self.strictConfiguration)
        tracker.setConfiguration(.default)
        _ = tracker.handle(event(.up, 0, 0, t: 0.008))
        #expect(tracker.configuration == .default)
        #expect(shortRightStroke(on: &tracker) == .deliver(Gesture(.right)))
    }

    @Test func cancelAppliesAPendingConfiguration() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        tracker.setConfiguration(Self.strictConfiguration)
        tracker.cancel()
        #expect(tracker.configuration == Self.strictConfiguration)
        #expect(!tracker.isStrokeActive)
    }

    @Test func setConfigurationToTheSameValueChangesNothing() {
        var tracker = StrokeTracker()
        tracker.setConfiguration(.default)
        #expect(tracker.configuration == .default)
        #expect(shortRightStroke(on: &tracker) == .deliver(Gesture(.right)))
    }

    @Test func aDownDuringAStrokeAppliesThePendingConfiguration() {
        var tracker = StrokeTracker()
        _ = tracker.handle(event(.down, 0, 0))
        tracker.setConfiguration(Self.strictConfiguration)
        // The up was lost (issue #9): the next down starts a new stroke and takes the new value.
        _ = tracker.handle(event(.down, 0, 0, t: 0.1))
        #expect(tracker.configuration == Self.strictConfiguration)
        _ = tracker.handle(event(.dragged, 30, 0, t: 0.108))
        #expect(tracker.handle(event(.up, 30, 0, t: 0.116)) == .replayClick(at: GesturePoint(x: 0, y: 0, timestamp: 0.1)))
    }
}
