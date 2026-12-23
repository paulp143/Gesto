import CoreGraphics
import GestoCore
import XCTest

/// Issue #304: the glow costs one outline of the whole trail per accepted point (at most `StrokeTrail.defaultMaximumPoints`). Like
/// `GestureFeedbackControllerPerformanceTests`, this is measured against an Xcode baseline and not asserted
/// against a wall-clock limit, because such limits flake on loaded CI runners and in Debug.
final class TrailGlowPerformanceTests: XCTestCase {
    /// A circle of as many points as the trail holds, radius 200, the largest trail the surface accepts.
    private static func circle() -> CGMutablePath {
        let path = CGMutablePath()
        let count = StrokeTrail.defaultMaximumPoints
        for index in 0..<count {
            let angle = Double(index) / Double(count) * 2 * Double.pi
            let point = CGPoint(x: 200 + 200 * cos(angle), y: 200 + 200 * sin(angle))
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }

    func testGlowOutlinePerformance() {
        let path = Self.circle()
        measure {
            for _ in 0..<100 {
                let outline = path.copy(
                    strokingWithWidth: 6,
                    lineCap: .round,
                    lineJoin: .round,
                    miterLimit: 10
                )
                XCTAssertFalse(outline.isEmpty)
            }
        }
    }
}
