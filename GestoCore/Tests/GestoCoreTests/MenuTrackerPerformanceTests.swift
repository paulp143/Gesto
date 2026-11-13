import XCTest
@testable import GestoCore

/// Performance budget for the menu state machine: a whole selection drag of ~200 points in under
/// 1 ms. Uses XCTest like the other performance tests: Swift Testing has no `measure`, and the
/// wall-clock budget is checked with `ContinuousClock`.
final class MenuTrackerPerformanceTests: XCTestCase {
    private static let anchor = GesturePoint(x: 500, y: 500, timestamp: 0)

    /// Root with a single entry at `right`; every other slot is a gap.
    private static func layout() -> MenuLayout {
        MenuLayout(root: MenuSlots([.right: .entry(MenuEntry(action: .system(.volumeUp), title: nil))]))
    }

    /// 200 drag points on a counter-clockwise circle of radius 100 around (100, 100).
    private static func dragPoints() -> [GesturePoint] {
        (0..<200).map { i in
            let radians = Double(i) * 1.8 * Double.pi / 180
            return GesturePoint(x: 100 + 100 * cos(radians), y: 100 - 100 * sin(radians), timestamp: Double(i) * 0.008)
        }
    }

    /// Opens the menu, drags along `points`, and releases on the last point.
    private static func run(_ tracker: inout MenuTracker, _ points: [GesturePoint]) -> MenuOutcome {
        _ = tracker.open(at: anchor)
        _ = tracker.handle(PointerEvent(.down, button: .secondary, at: GesturePoint(x: 100, y: 100, timestamp: 0)))
        for point in points {
            _ = tracker.handle(PointerEvent(.dragged, button: .secondary, at: point))
        }
        return tracker.handle(PointerEvent(.up, button: .secondary, at: points[points.count - 1]))
    }

    func testSelectionDragEndsOnTheExpectedSlot() {
        var tracker = MenuTracker(layout: Self.layout())
        let points = Self.dragPoints()
        XCTAssertEqual(points.count, 200)
        // The circle ends at 358.2°, i.e. `right`: the entry fires and the menu closes.
        let outcome = Self.run(&tracker, points)
        XCTAssertEqual(outcome.selection, .system(.volumeUp))
        XCTAssertFalse(tracker.isOpen)
    }

    func testSelectionDragStaysBelowOneMillisecond() {
        let points = Self.dragPoints()
        let iterations = 1_000
        var selected = 0
        let elapsed = ContinuousClock().measure {
            for _ in 0..<iterations {
                var tracker = MenuTracker(layout: Self.layout())
                if Self.run(&tracker, points).selection != nil { selected += 1 }
            }
        }
        XCTAssertEqual(selected, iterations)
        XCTAssertLessThan(elapsed / iterations, .milliseconds(1))
    }
}
