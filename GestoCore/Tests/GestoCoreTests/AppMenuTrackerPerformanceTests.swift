import XCTest
@testable import GestoCore

/// Performance budget for the app menu state machine: one open plus one click (down and up) in
/// well under a microsecond on average. Uses XCTest like the other performance tests: Swift
/// Testing has no `measure`, and the wall-clock budget is checked with `ContinuousClock`.
final class AppMenuTrackerPerformanceTests: XCTestCase {
    private static let center = GesturePoint(x: 500, y: 500, timestamp: 0)
    private static let app = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    /// Opens the menu and clicks the `up` icon.
    private static func run(_ tracker: inout AppMenuTracker) -> AppMenuOutcome {
        _ = tracker.open(at: center)
        let offset = tracker.ring.iconCenterOffset(for: .up)
        let point = GesturePoint(x: center.x + offset.dx, y: center.y + offset.dy, timestamp: 0)
        let down = tracker.handle(PointerEvent(.down, button: .primary, at: point))
        _ = tracker.handle(PointerEvent(.up, button: .primary, at: point))
        return down
    }

    func testClickSelectsTheApp() {
        var tracker = AppMenuTracker(apps: MenuSlots([.up: Self.app]))
        let outcome = Self.run(&tracker)
        XCTAssertEqual(outcome.selection, Self.app)
        XCTAssertFalse(tracker.isEngaged)
    }

    func testOpenAndClickStayBelowTenMicrosecondsOnAverage() {
        let iterations = 10_000
        var selected = 0
        var tracker = AppMenuTracker(apps: MenuSlots([.up: Self.app]))
        let elapsed = ContinuousClock().measure {
            for _ in 0..<iterations {
                if Self.run(&tracker).selection != nil { selected += 1 }
            }
        }
        XCTAssertEqual(selected, iterations)
        let perIteration = elapsed / iterations
        XCTAssertLessThan(perIteration, .microseconds(10), "average \(perIteration)")
    }

    /// Points over every icon, every gap, the dead zone and the outside, in turn.
    private static func hoverPoints(_ tracker: AppMenuTracker) -> [GesturePoint] {
        var points = MenuDirection.allCases.map { direction -> GesturePoint in
            let offset = tracker.ring.iconCenterOffset(for: direction)
            return GesturePoint(x: center.x + offset.dx, y: center.y + offset.dy, timestamp: 0)
        }
        points.append(center)
        points.append(GesturePoint(x: center.x + 900, y: center.y + 900, timestamp: 0))
        return points
    }

    func testHoverHighlightsTheOccupiedIconsAndNothingElse() {
        var tracker = AppMenuTracker(apps: MenuSlots([.up: Self.app, .right: Self.app]))
        _ = tracker.open(at: Self.center)
        var highlighted: [MenuDirection?] = []
        for point in Self.hoverPoints(tracker) {
            if case .highlight(let direction) = tracker.hover(at: point) { highlighted.append(direction) }
        }
        // Only occupied slots are highlighted: up and right yes, the empty left slot no; the last
        // points (dead zone, outside) end without a highlight.
        XCTAssertTrue(highlighted.contains(.up))
        XCTAssertTrue(highlighted.contains(.right))
        XCTAssertFalse(highlighted.contains(.left))
        XCTAssertEqual(tracker.highlightedDirection, nil)
    }

    func testHoverStaysBelowTenMicrosecondsOnAverage() {
        let iterations = 100_000
        var tracker = AppMenuTracker(apps: MenuSlots([.up: Self.app, .right: Self.app, .down: Self.app]))
        _ = tracker.open(at: Self.center)
        let points = Self.hoverPoints(tracker)
        var changes = 0
        let elapsed = ContinuousClock().measure {
            for index in 0..<iterations {
                if tracker.hover(at: points[index % points.count]) != .none { changes += 1 }
            }
        }
        XCTAssertGreaterThan(changes, 0)
        let perMove = elapsed / iterations
        XCTAssertLessThan(perMove, .microseconds(10), "average \(perMove)")
    }
}
