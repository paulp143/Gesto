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

    func testStrokeStaysBelowOneMillisecond() {
        let events = Self.typicalStroke()
        var tracker = StrokeTracker()
        let iterations = 1_000
        var last = StrokeDecision.passThrough
        let elapsed = ContinuousClock().measure {
            for _ in 0..<iterations {
                last = Self.runStroke(events, on: &tracker)
            }
        }
        XCTAssertEqual(last, .deliver(Gesture(.right, .down)))
        XCTAssertLessThan(elapsed / iterations, .milliseconds(1))
    }
}
