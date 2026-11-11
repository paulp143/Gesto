import XCTest
@testable import GestoCore

/// Performance budget from issue #1: a typical gesture (~200 points) in under 1 ms.
final class RecognizerPerformanceTests: XCTestCase {
    /// 200 points: 100 to the right, then 100 downward, with a deterministic 0–2 pt wobble.
    private static func typicalStroke() -> [GesturePoint] {
        var points: [GesturePoint] = []
        points.reserveCapacity(200)
        for i in 0..<100 {
            points.append(GesturePoint(x: 100 + Double(i) * 2, y: 100 + Double(i % 3), timestamp: Double(i) * 0.008))
        }
        for i in 0..<100 {
            points.append(GesturePoint(x: 298 + Double(i % 3), y: 102 + Double(i) * 2, timestamp: Double(100 + i) * 0.008))
        }
        return points
    }

    func testTypicalStrokeIsRecognizedCorrectly() {
        let points = Self.typicalStroke()
        XCTAssertEqual(points.count, 200)
        XCTAssertEqual(GestureRecognizer.recognize(points), Gesture(.right, .down))
    }

    func testRecognitionPerformance() {
        let points = Self.typicalStroke()
        measure {
            for _ in 0..<1_000 {
                _ = GestureRecognizer.recognize(points)
            }
        }
    }

    func testRecognitionStaysBelowOneMillisecond() {
        let points = Self.typicalStroke()
        let iterations = 1_000
        var last = Gesture.empty
        let elapsed = ContinuousClock().measure {
            for _ in 0..<iterations {
                last = GestureRecognizer.recognize(points)
            }
        }
        XCTAssertEqual(last, Gesture(.right, .down))
        XCTAssertLessThan(elapsed / iterations, .milliseconds(1))
    }
}
