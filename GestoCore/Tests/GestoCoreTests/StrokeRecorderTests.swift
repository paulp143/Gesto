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
private func stroke(_ waypoints: [(Double, Double)], steps: Int = 10, button: PointerButton = .secondary) -> [PointerEvent] {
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
        return PointerEvent(phase, button: button, at: point)
    }
}

/// Feeds `events` through a real tracker and the recorder; returns how many commits happened.
@discardableResult
private func feed(_ events: [PointerEvent], tracker: inout StrokeTracker, recorder: inout StrokeRecorder) -> Int {
    var commits = 0
    for event in events {
        let decision = tracker.handle(event)
        if recorder.observe(event, decision: decision) { commits += 1 }
    }
    return commits
}

@Suite("Stroke recorder")
struct StrokeRecorderTests {
    @Test func recordsDeliveredStrokeWithAllRawPoints() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        let events = stroke([(100, 100), (300, 100)])
        feed(events, tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 1)
        #expect(recorder.strokes[0] == events.map(\.point))
        #expect(events.count == 11)
    }

    @Test func recordsOverflowedStroke() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        var waypoints: [(Double, Double)] = [(100, 100)]
        for index in 1...12 {
            waypoints.append((index.isMultiple(of: 2) ? 100 : 400, 100 + Double(index) * 80))
        }
        let events = stroke(waypoints, steps: 5)
        var lastDecision: StrokeDecision = .passThrough
        for event in events {
            lastDecision = tracker.handle(event)
            recorder.observe(event, decision: lastDecision)
        }
        #expect(lastDecision == .suppress)
        #expect(recorder.strokeCount == 1)
    }

    @Test func ignoresClick() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        let commits = feed([event(.down, 100, 100), event(.up, 100, 100)], tracker: &tracker, recorder: &recorder)
        #expect(commits == 0)
        #expect(recorder.strokeCount == 0)
        #expect(!recorder.isStrokeActive)
    }

    @Test func ignoresPassThroughEvents() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        feed(stroke([(100, 100), (300, 100)], button: .primary), tracker: &tracker, recorder: &recorder)
        feed([event(.dragged, 100, 100), event(.dragged, 150, 100), event(.up, 200, 100)], tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 0)
    }

    @Test func downDuringActiveStrokeRestartsStroke() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        feed([event(.down, 10, 10), event(.dragged, 60, 10)], tracker: &tracker, recorder: &recorder)
        let second = stroke([(500, 500), (700, 500)])
        feed(second, tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 1)
        #expect(recorder.strokes[0].first == second.first?.point)
        #expect(recorder.strokes[0].count == second.count)
    }

    @Test func otherButtonEventsDuringActiveStrokeDoNotDisturbIt() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        let secondary = stroke([(100, 100), (300, 100)])
        // Secondary stroke starts, then a primary button click happens in the middle of it.
        feed(Array(secondary[0..<4]), tracker: &tracker, recorder: &recorder)
        feed([event(.down, 50, 50, button: .primary), event(.dragged, 60, 50, button: .primary), event(.up, 60, 50, button: .primary)],
             tracker: &tracker, recorder: &recorder)
        feed(Array(secondary[4...]), tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 1)
        #expect(recorder.strokes[0] == secondary.map(\.point))
    }

    @Test func committedStrokeDoesNotRetainBufferCapacity() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        feed(stroke([(100, 100), (300, 100)]), tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokes[0].capacity < 100)
    }

    @Test func cancelStrokeDiscardsActiveStroke() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        feed([event(.down, 100, 100), event(.dragged, 200, 100)], tracker: &tracker, recorder: &recorder)
        recorder.cancelStroke()
        tracker.cancel()
        feed([event(.up, 300, 100)], tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 0)
        #expect(!recorder.isStrokeActive)
    }

    @Test func stopsAtMaximumStrokes() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder(limits: .init(maximumStrokes: 2))
        for _ in 0..<3 {
            feed(stroke([(100, 100), (300, 100)]), tracker: &tracker, recorder: &recorder)
        }
        #expect(recorder.strokeCount == 2)
        #expect(recorder.isFull)
    }

    @Test func discardsStrokeExceedingPointLimit() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder(limits: .init(maximumPointsPerStroke: 5))
        feed(stroke([(100, 100), (300, 100)]), tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 0)
        feed(stroke([(100, 100), (300, 100)], steps: 4), tracker: &tracker, recorder: &recorder)
        #expect(recorder.strokeCount == 1)
    }

    @Test func observeReturnsTrueOnlyOnCommit() {
        var tracker = StrokeTracker()
        var recorder = StrokeRecorder()
        #expect(feed(stroke([(100, 100), (300, 100)]), tracker: &tracker, recorder: &recorder) == 1)
        #expect(feed([event(.down, 100, 100), event(.up, 100, 100)], tracker: &tracker, recorder: &recorder) == 0)
    }

    @Test func limitsAreClamped() {
        let limits = StrokeRecorder.Limits(maximumStrokes: 0, maximumPointsPerStroke: 1)
        #expect(limits.maximumStrokes == 1)
        #expect(limits.maximumPointsPerStroke == 2)
    }

    @Test func defaultLimits() {
        #expect(StrokeRecorder.Limits.default.maximumStrokes == 50)
        #expect(StrokeRecorder.Limits.default.maximumPointsPerStroke == 4096)
    }
}
