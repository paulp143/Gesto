import Testing
@testable import GestoCore

/// Straight polyline through `waypoints`, `steps` interpolated points per leg, 8 ms apart.
private func path(_ waypoints: [(Double, Double)], steps: Int = 10) -> [GesturePoint] {
    var points: [GesturePoint] = []
    for leg in 0..<(waypoints.count - 1) {
        let (ax, ay) = waypoints[leg]
        let (bx, by) = waypoints[leg + 1]
        for step in 0..<steps {
            let t = Double(step) / Double(steps)
            points.append(GesturePoint(x: ax + (bx - ax) * t, y: ay + (by - ay) * t, timestamp: Double(points.count) * 0.008))
        }
    }
    let (lx, ly) = waypoints[waypoints.count - 1]
    points.append(GesturePoint(x: lx, y: ly, timestamp: Double(points.count) * 0.008))
    return points
}

@Suite("GestureRecognizer")
struct GestureRecognizerTests {
    @Test func emptyInputGivesEmptyGesture() {
        #expect(GestureRecognizer.recognize([GesturePoint]()) == .empty)
    }

    @Test func singlePointGivesEmptyGesture() {
        #expect(GestureRecognizer.recognize([GesturePoint(x: 10, y: 10, timestamp: 0)]) == .empty)
    }

    @Test func straightRight() {
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0)])) == Gesture(.right))
    }

    @Test func straightUp() {
        #expect(GestureRecognizer.recognize(path([(0, 100), (0, 0)])) == Gesture(.up))
    }

    @Test func jitterBelowMinimumLength() {
        #expect(GestureRecognizer.recognize(path([(0, 0), (15, 0)])) == .empty)
    }

    @Test func twoDirections() {
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0), (100, 100)])) == Gesture(.right, .down))
    }

    @Test func reversal() {
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0), (0, 0)])) == Gesture(.right, .left))
    }

    @Test func repeatedDirectionIsMerged() {
        let gesture = GestureRecognizer.recognize(path([(0, 0), (60, 0), (60, 0), (120, 0)]))
        #expect(gesture == Gesture(.right))
        #expect(gesture.directions.count == 1)
    }

    @Test func nonFinitePointsAreIgnored() {
        let points = [
            GesturePoint(x: 0, y: 0, timestamp: 0),
            GesturePoint(x: .nan, y: 5, timestamp: 0.008),
            GesturePoint(x: 5, y: .infinity, timestamp: 0.016),
            GesturePoint(x: 100, y: 0, timestamp: 0.024),
        ]
        #expect(GestureRecognizer.recognize(points) == Gesture(.right))
    }

    @Test func customMinimumLength() {
        let points = path([(0, 0), (40, 0)])
        let strict = RecognizerConfiguration(minimumSegmentLength: 50)
        #expect(GestureRecognizer.recognize(points, configuration: strict) == .empty)
        #expect(GestureRecognizer.recognize(points) == Gesture(.right))
    }

    @Test func streamingMatchesBatch() {
        let points = path([(0, 0), (100, 0), (100, 100)])
        var recognizer = GestureRecognizer()
        for point in points {
            recognizer.append(point)
        }
        #expect(recognizer.finish() == GestureRecognizer.recognize(points))
    }

    @Test func finishResetsState() {
        var recognizer = GestureRecognizer()
        for point in path([(0, 0), (100, 0)]) {
            recognizer.append(point)
        }
        #expect(recognizer.finish() == Gesture(.right))
        #expect(recognizer.isTracking == false)

        for point in path([(0, 100), (0, 0)]) {
            recognizer.append(point)
        }
        #expect(recognizer.finish() == Gesture(.up))
    }

    @Test func resetDiscardsStroke() {
        var recognizer = GestureRecognizer()
        for point in path([(0, 0), (100, 0)]) {
            recognizer.append(point)
        }
        recognizer.reset()
        #expect(recognizer.isTracking == false)
        #expect(recognizer.finish() == .empty)
    }

    /// Pins the hysteresis: a second leg inside the ambiguity band (~48°) keeps the previous
    /// direction instead of switching to the dominant vertical component.
    @Test func diagonalAfterHorizontalKeepsHorizontal() {
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0), (190, 100)])) == Gesture(.right))
    }

    @Test func diagonalOutsideBandSwitchesDirection() {
        // Second leg at ~63° is outside the 35°–55° band, so it is unambiguously down.
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0), (150, 100)])) == Gesture(.right, .down))
    }

    @Test func minimumLengthBoundaryIsInclusive() {
        #expect(GestureRecognizer.recognize(path([(0, 0), (20, 0)])) == Gesture(.right))
        #expect(GestureRecognizer.recognize(path([(0, 0), (19.99, 0)])) == .empty)
    }

    @Test(arguments: [10.0, 15.0])
    func shortHookMidStrokeIsIgnored(height: Double) {
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0), (100, height), (200, height)])) == Gesture(.right))
    }

    @Test func timestampsDoNotAffectRecognition() {
        let points = path([(0, 0), (100, 0), (100, 100)])
        let scrambled = points.map { GesturePoint(x: $0.x, y: $0.y, timestamp: -.infinity) }
        let reversed = zip(points, points.reversed()).map { GesturePoint(x: $0.x, y: $0.y, timestamp: $1.timestamp) }
        #expect(GestureRecognizer.recognize(points) == Gesture(.right, .down))
        #expect(GestureRecognizer.recognize(scrambled) == Gesture(.right, .down))
        #expect(GestureRecognizer.recognize(reversed) == Gesture(.right, .down))
    }

    /// Zigzag of `legs` horizontal legs of 50 pt: → ← → ← …
    private func zigzag(legs: Int) -> [GesturePoint] {
        path((0...legs).map { leg in (leg.isMultiple(of: 2) ? 0 : 50, 0) })
    }

    @Test func strokeAtDirectionLimitIsRecognized() {
        let gesture = GestureRecognizer.recognize(zigzag(legs: 8))
        #expect(gesture.directions.count == 8)
        #expect(gesture.directions.first == .right)
    }

    @Test func strokeAboveDirectionLimitIsDiscarded() {
        #expect(GestureRecognizer.recognize(zigzag(legs: 9)) == .empty)
    }

    @Test func customDirectionLimit() {
        let configuration = RecognizerConfiguration(maximumDirections: 2)
        #expect(GestureRecognizer.recognize(path([(0, 0), (100, 0), (100, 100)]), configuration: configuration) == Gesture(.right, .down))
        #expect(GestureRecognizer.recognize(zigzag(legs: 3), configuration: configuration) == .empty)
    }

    @Test func overflowStaysDiscardedUntilFinish() {
        var recognizer = GestureRecognizer(configuration: RecognizerConfiguration(maximumDirections: 2))
        for point in zigzag(legs: 3) + path([(0, 0), (0, 100)]) {
            recognizer.append(point)
        }
        #expect(recognizer.finish() == .empty)

        for point in path([(0, 100), (0, 0)]) {
            recognizer.append(point)
        }
        #expect(recognizer.finish() == Gesture(.up))
    }

    @Test func resetClearsOverflow() {
        var recognizer = GestureRecognizer(configuration: RecognizerConfiguration(maximumDirections: 2))
        for point in zigzag(legs: 3) {
            recognizer.append(point)
        }
        recognizer.reset()
        for point in path([(0, 0), (100, 0)]) {
            recognizer.append(point)
        }
        #expect(recognizer.finish() == Gesture(.right))
    }

    @Test func isTrackingAfterFirstPoint() {
        var recognizer = GestureRecognizer()
        #expect(recognizer.isTracking == false)
        recognizer.append(GesturePoint(x: 0, y: 0, timestamp: 0))
        #expect(recognizer.isTracking == true)
    }

    @Test func liveAccessorsReportMergedDirections() {
        var recognizer = GestureRecognizer()
        for point in path([(0, 0), (100, 0), (100, 100)]) {
            recognizer.append(point)
        }
        #expect(recognizer.directionCount == 2)
        #expect(recognizer.lastDirection == .down)
    }

    @Test func liveAccessorsAreEmptyAfterResetAndFinish() {
        var recognizer = GestureRecognizer()
        for point in path([(0, 0), (100, 0)]) {
            recognizer.append(point)
        }
        recognizer.reset()
        #expect(recognizer.directionCount == 0)
        #expect(recognizer.lastDirection == nil)

        for point in path([(0, 0), (100, 0)]) {
            recognizer.append(point)
        }
        _ = recognizer.finish()
        #expect(recognizer.directionCount == 0)
        #expect(recognizer.lastDirection == nil)
    }

    @Test func overflowIsExposedAndClearsDirections() {
        var recognizer = GestureRecognizer(configuration: RecognizerConfiguration(maximumDirections: 2))
        for point in zigzag(legs: 3) {
            recognizer.append(point)
        }
        #expect(recognizer.isOverflowed == true)
        #expect(recognizer.directionCount == 0)
        recognizer.reset()
        #expect(recognizer.isOverflowed == false)
    }
}
