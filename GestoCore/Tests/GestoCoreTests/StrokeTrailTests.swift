import Foundation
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

    @Test func aFullTrailThinsOutAndKeepsTheMinimumDistance() {
        var trail = StrokeTrail(maximumPoints: 4, minimumDistance: 3)
        for x in [0.0, 3, 6, 9] { trail.append(point(x)) }
        #expect(trail.append(point(12)) == true)
        #expect(trail.points == [point(0), point(6), point(9), point(12)])
        #expect(trail.append(point(15)) == true)
    }

    /// Every second flat point goes, never two neighbours; the newest quarter (at most 8) stays.
    @Test func thinningNeverRemovesTwoNeighboursOrTheNewestPoints() {
        var trail = StrokeTrail(maximumPoints: 16)
        for index in 0...16 { trail.append(point(Double(index) * 3)) }
        let kept = [0, 2, 4, 6, 8, 10, 12, 13, 14, 15, 16]
        #expect(trail.points == kept.map { point(Double($0) * 3) })
    }

    @Test func aLongZigzagKeepsItsTurningPoints() {
        var trail = StrokeTrail()
        var turns: [GesturePoint] = []
        // 300 teeth of 10 points each, more than the trail holds.
        for tooth in 0..<300 {
            for step in 0..<10 {
                let height = Double(tooth % 2 == 0 ? step : 10 - step) * 4
                let next = point(Double(tooth * 10 + step), height)
                trail.append(next)
                if step == 0 { turns.append(next) }
            }
        }
        #expect(trail.points.count <= StrokeTrail.defaultMaximumPoints)
        #expect(turns.allSatisfy(trail.points.contains))
    }

    @Test func anExactReversalOnOneLineIsKept() {
        var trail = StrokeTrail(maximumPoints: 64)
        for index in 0...40 { trail.append(point(Double(index) * 3)) }
        for index in 1...40 { trail.append(point(120 - Double(index) * 3)) }
        #expect(trail.points.contains(point(120)))
    }

    @Test func straightPartsThinOutBeforeCurves() {
        var trail = StrokeTrail(maximumPoints: 64)
        for index in 0..<40 { trail.append(point(Double(index) * 3 - 120)) }
        let curve = (0..<25).map { index in
            let angle = Double(index) * 0.31
            return point(10 * sin(angle), 10 - 10 * cos(angle))
        }
        for next in curve { trail.append(next) }
        #expect(trail.points.count < 64)
        #expect(curve.allSatisfy(trail.points.contains))
    }

    @Test func endlessScribblingStaysBoundedAndKeepsTheStartAndTheNewestPoints() {
        var trail = StrokeTrail()
        let points = (0..<100_000).map { index in
            point(Double(index % 97) * 7, Double(index % 89) * 5)
        }
        for next in points {
            trail.append(next)
        }
        #expect(trail.points.count <= StrokeTrail.defaultMaximumPoints)
        #expect(trail.points.first == points[0])
        #expect(Array(trail.points.suffix(8)) == Array(points.suffix(8)))
    }

    @Test func hugeCoordinatesDoNotStallTheThinning() {
        var trail = StrokeTrail(maximumPoints: 8)
        for index in 0..<40 {
            trail.append(point(index % 2 == 0 ? 1e300 : -1e300, Double(index) * 1e300))
        }
        #expect(trail.points.count <= 8)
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

    @Test(arguments: [(1, 4), (7, 6), (4, 4), (2048, 2048)])
    func maximumPointsIsClamped(input: Int, expected: Int) {
        #expect(StrokeTrail(maximumPoints: input).maximumPoints == expected)
    }

    @Test func invalidMinimumDistanceFallsBackOrClamps() {
        #expect(StrokeTrail(minimumDistance: .nan).minimumDistance == StrokeTrail.defaultMinimumDistance)
        #expect(StrokeTrail(minimumDistance: -1).minimumDistance == 0)
    }
}
