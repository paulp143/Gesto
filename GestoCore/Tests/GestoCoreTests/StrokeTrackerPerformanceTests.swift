import Foundation
import XCTest
@testable import GestoCore

/// Issue #5: the event-tap callback must stay O(1). A typical 200-event stroke through
/// `StrokeTracker` must take well under 1 ms.
final class StrokeTrackerPerformanceTests: XCTestCase {
    /// 200 secondary-button events: down, 198 drags, up. 100 to the right, then 100 downward,
    /// with a deterministic 0–2 pt wobble.
    private static func typicalStroke() -> [PointerEvent] {
        var events: [PointerEvent] = []
        events.reserveCapacity(200)
        for i in 0..<200 {
            let point = i < 100
                ? GesturePoint(x: 100 + Double(i) * 2, y: 100 + Double(i % 3), timestamp: Double(i) * 0.008)
                : GesturePoint(x: 298 + Double(i % 3), y: 102 + Double(i - 100) * 2, timestamp: Double(i) * 0.008)
            let phase: PointerEvent.Phase = i == 0 ? .down : (i == 199 ? .up : .dragged)
            events.append(PointerEvent(phase, button: .secondary, at: point))
        }
        return events
    }

    private static func runStroke(_ events: [PointerEvent], on tracker: inout StrokeTracker) -> StrokeDecision {
        var last = StrokeDecision.passThrough
        for event in events {
            last = tracker.handle(event)
        }
        return last
    }

    func testTypicalStrokeDelivers() {
        var tracker = StrokeTracker()
        XCTAssertEqual(Self.runStroke(Self.typicalStroke(), on: &tracker), .deliver(Gesture(.right, .down)))
    }

    func testStrokePerformance() {
        let events = Self.typicalStroke()
        var tracker = StrokeTracker()
        measure {
            for _ in 0..<1_000 {
                _ = Self.runStroke(events, on: &tracker)
            }
        }
    }

    func testStrokeWithFeedbackPerformance() {
        let events = Self.typicalStroke()
        var tracker = StrokeTracker()
        measure {
            for _ in 0..<1_000 {
                tracker = StrokeTracker()
                for event in events {
                    _ = tracker.handleWithFeedback(event)
                }
            }
        }
    }

    /// Repeated strokes through one tracker keep producing the same result. The per-stroke
    /// time budget is evaluated by `measure` against an Xcode baseline, not by a hard
    /// wall-clock assertion, because such thresholds flake on loaded CI runners and in Debug.
    func testRepeatedStrokesStayCorrect() {
        let events = Self.typicalStroke()
        var tracker = StrokeTracker()
        var last = StrokeDecision.passThrough
        for _ in 0..<1_000 {
            last = Self.runStroke(events, on: &tracker)
        }
        XCTAssertEqual(last, .deliver(Gesture(.right, .down)))
        XCTAssertFalse(tracker.isStrokeActive)
    }

    func testTrailAppendPerformance() {
        measure {
            var trail = StrokeTrail()
            for index in 0..<100_000 {
                trail.append(GesturePoint(x: Double(index % 1000) * 5, y: Double(index / 1000) * 5, timestamp: 0))
            }
        }
    }

    /// Scribbling in loops: no flat points to drop, so thinning has to raise its tolerance.
    func testTrailScribblePerformance() {
        let points = (0..<100_000).map { index in
            let angle = Double(index) * 0.2
            return GesturePoint(x: 500 + 40 * cos(angle) + Double(index % 500), y: 500 + 40 * sin(angle), timestamp: 0)
        }
        measure {
            var trail = StrokeTrail()
            for point in points {
                trail.append(point)
            }
        }
    }

    /// Key-trigger stroke (issue #281): the same 200 points, driven by a key down, `handleMove` and a key up.
    private static func keyStroke(on tracker: inout StrokeTracker, points: [GesturePoint]) -> StrokeOutcome {
        _ = tracker.handleKey(.keyDown(code: 105, modifiers: [], isRepeat: false), at: points[0])
        for point in points.dropFirst().dropLast() {
            _ = tracker.handleMove(to: point)
        }
        return tracker.handleKey(.keyUp(code: 105), at: points[points.count - 1])
    }

    func testKeyStrokeDelivers() throws {
        let key = try XCTUnwrap(TriggerKey(code: 105, label: "F13"))
        var tracker = StrokeTracker(trigger: GestureTrigger(key: key))
        let points = Self.typicalStroke().map(\.point)
        XCTAssertEqual(Self.keyStroke(on: &tracker, points: points).decision, .deliver(Gesture(.right, .down)))
    }

    func testKeyStrokePerformance() throws {
        let key = try XCTUnwrap(TriggerKey(code: 105, label: "F13"))
        let points = Self.typicalStroke().map(\.point)
        var tracker = StrokeTracker(trigger: GestureTrigger(key: key))
        measure {
            for _ in 0..<1_000 {
                _ = Self.keyStroke(on: &tracker, points: points)
            }
        }
    }

    /// Two triggers (issue #376): the same stroke through the arbitrating tracker.
    func testTwoTriggerStrokePerformance() throws {
        let events = Self.typicalStroke()
        let hold = try XCTUnwrap(GestureTrigger(holding: [.control, .option]))
        var tracker = GestureTriggerTracker(triggers: GestureTriggers(.secondaryButtonDrag, second: hold))
        var last = StrokeDecision.passThrough
        measure {
            for _ in 0..<1_000 {
                for event in events {
                    last = tracker.handleWithFeedback(event).decision
                }
            }
        }
        XCTAssertEqual(last, .deliver(Gesture(.right, .down)))
    }
}
