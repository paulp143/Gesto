import Testing
@testable import GestoCore

private func feedbackEvent(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, button: PointerButton = .secondary) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: 0))
}

/// Events of a stroke along `waypoints`, `steps` points per leg; first is down, last is up.
private func feedbackStroke(_ waypoints: [(Double, Double)], steps: Int = 10) -> [PointerEvent] {
    var points: [(Double, Double)] = []
    for leg in 0..<(waypoints.count - 1) {
        let (ax, ay) = waypoints[leg]
        let (bx, by) = waypoints[leg + 1]
        for step in 0..<steps {
            let t = Double(step) / Double(steps)
            points.append((ax + (bx - ax) * t, ay + (by - ay) * t))
        }
    }
    points.append(waypoints[waypoints.count - 1])
    return points.enumerated().map { index, point in
        let phase: PointerEvent.Phase = index == 0 ? .down : (index == points.count - 1 ? .up : .dragged)
        return feedbackEvent(phase, point.0, point.1)
    }
}

/// Runs `events` through a fresh tracker and returns every outcome.
private func outcomes(_ events: [PointerEvent], configuration: RecognizerConfiguration = .default) -> [StrokeOutcome] {
    var tracker = StrokeTracker(configuration: configuration)
    return events.map { tracker.handleWithFeedback($0) }
}

private func updates(_ outcomes: [StrokeOutcome]) -> [StrokeFeedbackUpdate] {
    outcomes.compactMap { outcome in
        if case .update(let update) = outcome.feedback { return update }
        return nil
    }
}

@Suite("StrokeTracker feedback")
struct StrokeTrackerFeedbackTests {
    @Test func plainClickShowsNothing() {
        let result = outcomes([
            feedbackEvent(.down, 0, 0),
            feedbackEvent(.dragged, 10, 5),
            feedbackEvent(.up, 5, 5),
        ])
        #expect(result.allSatisfy { $0.feedback == .none })
        #expect(result.last?.decision == .replayClick(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
    }

    @Test func firstDragOutsideRadiusStartsTheTrail() throws {
        let result = outcomes(feedbackStroke([(0, 0), (100, 0)]))
        let first = try #require(updates(result).first)
        #expect(first.isFirst == true)
        #expect(first.origin == GesturePoint(x: 0, y: 0, timestamp: 0))
        #expect(first.addedDirection == .right)
        #expect(first.isOverflowed == false)
    }

    @Test func laterDragsInSameDirectionAddNothing() throws {
        let all = updates(outcomes(feedbackStroke([(0, 0), (100, 0)])))
        #expect(all.count > 2)
        #expect(all.dropFirst().allSatisfy { $0.isFirst == false && $0.addedDirection == nil })
    }

    @Test func turnAddsTheNewDirection() {
        let all = updates(outcomes(feedbackStroke([(0, 0), (100, 0), (100, 100)])))
        #expect(all.compactMap(\.addedDirection) == [.right, .down])
    }

    @Test func upDeliversAndReportsRecognizedGesture() throws {
        let result = outcomes(feedbackStroke([(0, 0), (100, 0), (100, 100)]))
        let last = try #require(result.last)
        #expect(last.decision == .deliver(Gesture(.right, .down)))
        #expect(last.feedback == .end(.recognized(Gesture(.right, .down))))
    }

    @Test func overflowShowsOverflowAndUpDiscards() throws {
        let configuration = RecognizerConfiguration(maximumDirections: 2)
        let result = outcomes(feedbackStroke([(0, 0), (100, 0), (100, 100), (0, 100)]), configuration: configuration)
        let all = updates(result)
        #expect(all.last?.isOverflowed == true)
        #expect(all.last?.addedDirection == nil)
        let last = try #require(result.last)
        #expect(last.decision == .suppress)
        #expect(last.feedback == .end(.discarded))
    }

    @Test func downDuringVisibleStrokeEndsIt() {
        var tracker = StrokeTracker()
        _ = tracker.handleWithFeedback(feedbackEvent(.down, 0, 0))
        _ = tracker.handleWithFeedback(feedbackEvent(.dragged, 100, 0))
        let outcome = tracker.handleWithFeedback(feedbackEvent(.down, 50, 50))
        #expect(outcome.feedback == .end(.discarded))
    }

    @Test func downDuringInvisibleStrokeShowsNothing() {
        var tracker = StrokeTracker()
        _ = tracker.handleWithFeedback(feedbackEvent(.down, 0, 0))
        #expect(tracker.handleWithFeedback(feedbackEvent(.down, 50, 50)).feedback == .none)
    }

    @Test func otherButtonsAndNonFiniteDragsShowNothing() {
        var tracker = StrokeTracker()
        #expect(tracker.handleWithFeedback(feedbackEvent(.down, 0, 0, button: .primary)).feedback == .none)
        _ = tracker.handleWithFeedback(feedbackEvent(.down, 0, 0))
        #expect(tracker.handleWithFeedback(feedbackEvent(.dragged, .nan, 0)).feedback == .none)
    }

    @Test func dragsAfterCancelPassThroughWithoutFeedback() {
        var tracker = StrokeTracker()
        _ = tracker.handleWithFeedback(feedbackEvent(.down, 0, 0))
        tracker.cancel()
        let outcome = tracker.handleWithFeedback(feedbackEvent(.dragged, 100, 0))
        #expect(outcome == StrokeOutcome(decision: .passThrough, feedback: .none))
    }

    @Test func upJumpingOutOfRadiusStillEnds() throws {
        var tracker = StrokeTracker()
        _ = tracker.handleWithFeedback(feedbackEvent(.down, 0, 0))
        let outcome = tracker.handleWithFeedback(feedbackEvent(.up, 100, 0))
        #expect(outcome.feedback == .end(.recognized(Gesture(.right))))
    }

    @Test(arguments: [
        [(0.0, 0.0), (100.0, 0.0)],
        [(0.0, 0.0), (100.0, 0.0), (100.0, 100.0)],
        [(0.0, 0.0), (0.0, 5.0)],
        [(0.0, 0.0), (100.0, 0.0), (100.0, 100.0), (0.0, 100.0), (0.0, 0.0)],
    ])
    func feedbackDoesNotChangeDecisions(_ waypoints: [(Double, Double)]) {
        let events = feedbackStroke(waypoints)
        var plain = StrokeTracker()
        var withFeedback = StrokeTracker()
        for event in events {
            #expect(plain.handle(event) == withFeedback.handleWithFeedback(event).decision)
        }
    }
}

@Suite("StrokeTracker visibility")
struct StrokeTrackerVisibilityTests {
    @Test("a stroke is visible only after it left the click radius")
    func visibleOnlyAfterLeavingClickRadius() {
        var tracker = StrokeTracker()
        #expect(tracker.isStrokeVisible == false)
        _ = tracker.handle(feedbackEvent(.down, 100, 100))
        #expect(tracker.isStrokeActive == true)
        #expect(tracker.isStrokeVisible == false)
        _ = tracker.handle(feedbackEvent(.dragged, 300, 100))
        #expect(tracker.isStrokeVisible == true)
        tracker.cancel()
        #expect(tracker.isStrokeVisible == false)
    }
}
