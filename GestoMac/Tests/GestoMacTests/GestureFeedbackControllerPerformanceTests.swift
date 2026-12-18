import GestoCore
import XCTest

/// Issue #177: the live feedback path must not get slower when the HUD and trail become configurable.
/// A typical 200-update stroke through `GestureFeedbackController` is measured against an Xcode baseline,
/// not asserted against a wall-clock limit, because such limits flake on loaded CI runners and in Debug
/// (same convention as `StrokeTrackerPerformanceTests` in GestoCore).
@MainActor
final class GestureFeedbackControllerPerformanceTests: XCTestCase {
    /// Surface that only counts calls, so the measurement does not include storing every trail copy.
    private final class CountingSurface: GestureFeedbackSurface {
        private(set) var trailCalls = 0
        private(set) var hudCalls = 0

        func beginStroke(at origin: GesturePoint) {}
        func setTrail(_ points: [GesturePoint]) { trailCalls += 1 }
        func setHUDText(_ text: String, hints: [String]) { hudCalls += 1 }
        func setHUDGesture(_ gesture: Gesture, name: String?, hints: [String]) { hudCalls += 1 }
        func hideTrail() {}
        func hideHUD() {}
    }

    /// 200 updates: 100 to the right, then 100 downward, with a deterministic 0–2 pt wobble. The first
    /// update carries `isFirst` and the right arrow, update 100 adds the down arrow.
    private static func typicalStroke() -> [StrokeFeedback] {
        let origin = GesturePoint(x: 100, y: 100, timestamp: 0)
        var updates: [StrokeFeedback] = []
        updates.reserveCapacity(201)
        for i in 0..<200 {
            let point = i < 100
                ? GesturePoint(x: 100 + Double(i + 1) * 2, y: 100 + Double(i % 3), timestamp: Double(i) * 0.008)
                : GesturePoint(x: 298 + Double(i % 3), y: 102 + Double(i - 99) * 2, timestamp: Double(i) * 0.008)
            let direction: Direction? = i == 0 ? .right : (i == 100 ? .down : nil)
            updates.append(.update(StrokeFeedbackUpdate(
                isFirst: i == 0,
                origin: origin,
                point: point,
                addedDirection: direction,
                isOverflowed: false
            )))
        }
        updates.append(.end(.discarded))
        return updates
    }

    private func makeController(surface: CountingSurface) -> GestureFeedbackController {
        GestureFeedbackController(surface: surface, timer: ManualOneShotTimer())
    }

    func testTypicalStrokeDrawsTrailAndBothArrows() {
        let surface = CountingSurface()
        let controller = makeController(surface: surface)
        for feedback in Self.typicalStroke() {
            controller.present(feedback)
        }
        XCTAssertGreaterThan(surface.trailCalls, 0)
        XCTAssertEqual(surface.hudCalls, 2)
        XCTAssertFalse(controller.isStrokeVisible)
    }

    func testStrokeFeedbackPerformance() {
        let updates = Self.typicalStroke()
        let surface = CountingSurface()
        let controller = makeController(surface: surface)
        measure {
            for _ in 0..<1_000 {
                for feedback in updates {
                    controller.present(feedback)
                }
            }
        }
    }
}
