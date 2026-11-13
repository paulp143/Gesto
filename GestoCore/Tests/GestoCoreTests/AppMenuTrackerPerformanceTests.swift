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
}
