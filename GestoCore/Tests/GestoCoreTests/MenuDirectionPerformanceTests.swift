import XCTest
@testable import GestoCore

/// Performance budget (same as the four-direction recognizer): a typical path of ~200 points
/// in under 1 ms. Uses XCTest like `RecognizerPerformanceTests`: Swift Testing has no `measure`,
/// and the wall-clock budget is checked with `ContinuousClock`.
final class MenuDirectionPerformanceTests: XCTestCase {
    /// 200 points on a counter-clockwise circle of radius 100, from 0° to just below 360°.
    private static func circlePoints() -> [GesturePoint] {
        var points: [GesturePoint] = []
        points.reserveCapacity(200)
        for i in 0..<200 {
            let radians = Double(i) * 1.8 * Double.pi / 180
            points.append(GesturePoint(x: 100 * cos(radians), y: -100 * sin(radians), timestamp: Double(i) * 0.008))
        }
        return points
    }

    private static func run(_ points: [GesturePoint], with classifier: MenuDirectionClassifier) -> MenuDirection? {
        var previous: MenuDirection?
        let origin = GesturePoint(x: 0, y: 0, timestamp: 0)
        for point in points {
            previous = classifier.classify(from: origin, to: point, previous: previous)
        }
        return previous
    }

    func testCircleIsClassifiedCorrectly() {
        let points = Self.circlePoints()
        XCTAssertEqual(points.count, 200)
        XCTAssertEqual(Self.run(points, with: MenuDirectionClassifier()), .right)
    }

    func testClassificationStaysBelowOneMillisecondPerPath() {
        let points = Self.circlePoints()
        let classifier = MenuDirectionClassifier()
        let iterations = 1_000
        var last: MenuDirection?
        let elapsed = ContinuousClock().measure {
            for _ in 0..<iterations {
                last = Self.run(points, with: classifier)
            }
        }
        XCTAssertEqual(last, .right)
        XCTAssertLessThan(elapsed / iterations, .milliseconds(1))
    }
}
