import Foundation
import XCTest
@testable import GestoCore

/// Issue #303: the arrow is computed for every accepted trail point, so one call must stay cheap.
/// Measures 200 calls on a full trail; the cost does not grow with the length of the trail.
final class TrailArrowPerformanceTests: XCTestCase {
    /// As many points as a trail holds, on a gentle curve, with a deterministic wobble.
    private static func fullTrail() -> [GesturePoint] {
        (0..<StrokeTrail.defaultMaximumPoints).map { index in
            let t = Double(index)
            return GesturePoint(x: 100 + t * 2, y: 100 + sin(t / 20) * 30 + Double(index % 3), timestamp: t)
        }
    }

    func testArrowPerformance() {
        let points = Self.fullTrail()
        measure {
            for _ in 0..<200 {
                _ = TrailArrow(points: points, lineWidth: 4, scale: 1, previousHeading: nil)
            }
        }
    }
}
