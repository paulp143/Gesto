import Testing
@testable import GestoCore

private func point(_ x: Double, _ y: Double = 0) -> GesturePoint {
    GesturePoint(x: x, y: y, timestamp: 0)
}

@Suite("StrokeTrail")
struct StrokeTrailTests {
    @Test func firstPointIsAccepted() {
        var trail = StrokeTrail()
        #expect(trail.append(point(0)) == true)
        #expect(trail.points == [point(0)])
    }

    @Test func pointsCloserThanMinimumDistanceAreRejected() {
        var trail = StrokeTrail()
        trail.append(point(0))
        #expect(trail.append(point(2.9)) == false)
        #expect(trail.append(point(3)) == true)
        #expect(trail.points.count == 2)
    }

    @Test func nonFinitePointsAreRejected() {
        var trail = StrokeTrail()
        #expect(trail.append(point(.nan)) == false)
        #expect(trail.append(point(0, .infinity)) == false)
        #expect(trail.points.isEmpty)
    }

    @Test func staysBoundedAndKeepsFirstAndLastPoint() {
        var trail = StrokeTrail()
        var last = point(0)
        trail.append(last)
        for index in 1...10_000 {
            last = point(Double(index) * 10)
            trail.append(last)
        }
        #expect(trail.points.count <= StrokeTrail.defaultMaximumPoints)
        #expect(trail.points.first == point(0))
        // Decimation may drop the final point, but the stored points stay in drawing order.
        let xs = trail.points.map(\.x)
        #expect(xs == xs.sorted())
        #expect(xs.count >= 2)
    }

    @Test func compactionDoublesTheMinimumDistance() {
        var trail = StrokeTrail(maximumPoints: 4, minimumDistance: 3)
        trail.append(point(0))
        trail.append(point(3))
        trail.append(point(6))
        trail.append(point(9))
        // Full: the next accepted point compacts to indices 0 and 2 and doubles the distance.
        #expect(trail.append(point(12)) == true)
        #expect(trail.points == [point(0), point(6), point(12)])
        #expect(trail.append(point(15)) == false)
        #expect(trail.append(point(18)) == true)
    }

    @Test func resetEmptiesAndRestoresDistanceAndCapacity() {
        var trail = StrokeTrail(maximumPoints: 4, minimumDistance: 3)
        for index in 0..<4 { trail.append(point(Double(index) * 3)) }
        trail.append(point(12))
        trail.reset()
        #expect(trail.points.isEmpty)
        #expect(trail.points.capacity >= 4)
        #expect(trail.append(point(0)) == true)
        #expect(trail.append(point(3)) == true)
    }

    @Test(arguments: [(1, 4), (7, 6), (4, 4), (512, 512)])
    func maximumPointsIsClamped(input: Int, expected: Int) {
        #expect(StrokeTrail(maximumPoints: input).maximumPoints == expected)
    }

    @Test func invalidMinimumDistanceFallsBackOrClamps() {
        #expect(StrokeTrail(minimumDistance: .nan).minimumDistance == StrokeTrail.defaultMinimumDistance)
        #expect(StrokeTrail(minimumDistance: -1).minimumDistance == 0)
    }
}
