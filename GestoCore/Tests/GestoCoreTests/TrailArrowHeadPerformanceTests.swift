import Foundation
import XCTest
@testable import GestoCore

/// Issue #303: the arrow is computed for every accepted trail point, so one call must stay cheap.
/// Measures 200 calls on a 512-point trail; the cost does not grow with the length of the trail.
final class TrailArrowHeadPerformanceTests: XCTestCase {
    /// 512 points on a gentle curve, with a deterministic wobble.
    private static func fullTrail() -> [GesturePoint] {
        (0..<StrokeTrail.defaultMaximumPoints).map { index in
            let t = Double(index)
            return GesturePoint(x: 100 + t * 2, y: 100 + sin(t / 20) * 30 + Double(index % 3), timestamp: t)
        }
    }

    func testArrowHeadPerformance() {
        let points = Self.fullTrail()
        measure {
            for _ in 0..<200 {
                _ = TrailArrowHead(points: points, lineWidth: 4, scale: 1)
            }
        }
    }
}
