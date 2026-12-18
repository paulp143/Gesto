import Foundation
import Testing
@testable import GestoCore

/// Points from `from` to `to` in steps of `step` points, including the end point. `timestamp` is the index.
private func trailLine(from: (Double, Double), to: (Double, Double), step: Double) -> [GesturePoint] {
    let dx = to.0 - from.0
    let dy = to.1 - from.1
    let distance = (dx * dx + dy * dy).squareRoot()
    let count = Int((distance / step).rounded(.down))
    var points: [GesturePoint] = []
    for index in 0...count {
        let fraction = min(Double(index) * step / distance, 1)
        points.append(GesturePoint(
            x: from.0 + dx * fraction,
            y: from.1 + dy * fraction,
            timestamp: Double(index)
        ))
    }
    if let last = points.last, (last.x, last.y) != to {
        points.append(GesturePoint(x: to.0, y: to.1, timestamp: Double(points.count)))
    }
    return points
}

@Suite("Trail arrow head (issue #303)")
struct TrailArrowHeadTests {
    @Test func noArrowForFewerThanTwoPoints() {
        #expect(TrailArrowHead(points: [], lineWidth: 4, scale: 1) == nil)
        let one = [GesturePoint(x: 1, y: 1, timestamp: 0)]
        #expect(TrailArrowHead(points: one, lineWidth: 4, scale: 1) == nil)
    }

    @Test func noArrowBelowTheMinimumChord() {
        let points = trailLine(from: (0, 0), to: (15, 0), step: 3)
        #expect(TrailArrowHead(points: points, lineWidth: 4, scale: 1) == nil)
    }

    @Test func noArrowForInvalidWidthOrScale() {
        let points = trailLine(from: (100, 100), to: (200, 100), step: 3)
        for width in [0, -1, Double.nan, Double.infinity] {
            #expect(TrailArrowHead(points: points, lineWidth: width, scale: 1) == nil, "width \(width)")
        }
        #expect(TrailArrowHead(points: points, lineWidth: 4, scale: 0) == nil)
    }

    @Test func lengthFormula() {
        #expect(TrailArrowHead.length(lineWidth: 4, scale: 1) == 14)
        #expect(TrailArrowHead.length(lineWidth: 2, scale: 1) == 12)
        #expect(abs(TrailArrowHead.length(lineWidth: 12, scale: 1.4) - 58.8) < 1e-9)
    }

    @Test func straightRightStroke() throws {
        let points = trailLine(from: (100, 100), to: (200, 100), step: 3)
        #expect(points.last?.x == 200)
        let head = try #require(TrailArrowHead(points: points, lineWidth: 4, scale: 1))
        #expect(head.tip == points.last)
        #expect(abs(head.lineEnd.x - (200 - 14 - 2)) < 1e-9)
        #expect(abs(head.lineEnd.y - 100) < 1e-9)
        #expect(abs(head.baseLeft.x - 186) < 1e-9)
        #expect(abs(head.baseRight.x - 186) < 1e-9)
        let sides = [head.baseLeft.y, head.baseRight.y].sorted()
        #expect(abs(sides[0] - (100 - 9.1)) < 1e-9)
        #expect(abs(sides[1] - (100 + 9.1)) < 1e-9)
        #expect(200 - points[head.lineEndIndex].x >= TrailArrowHead.minimumChordLength)
    }

    @Test func straightUpStrokePointsUp() throws {
        let points = trailLine(from: (0, 100), to: (0, 0), step: 3)
        let head = try #require(TrailArrowHead(points: points, lineWidth: 4, scale: 1))
        #expect(head.baseLeft.y > head.tip.y)
        #expect(head.baseRight.y > head.tip.y)
    }

    @Test func lookbackIsBounded() throws {
        // A long line, then 40 tiny steps: no point within the lookback is 16 pt away from the tip.
        var points = trailLine(from: (0, 0), to: (300, 0), step: 3)
        for index in 1...40 {
            points.append(GesturePoint(x: 300 + Double(index) * 0.1, y: 0, timestamp: Double(points.count)))
        }
        #expect(TrailArrowHead(points: points, lineWidth: 4, scale: 1) == nil)

        let normal = trailLine(from: (0, 0), to: (300, 0), step: 3)
        let head = try #require(TrailArrowHead(points: normal, lineWidth: 4, scale: 1))
        #expect(head.lineEndIndex >= normal.count - 1 - TrailArrowHead.lookback(forChord: 16))
    }

    @Test func lookbackGrowsWithTheChordAndIsCapped() {
        #expect(TrailArrowHead.lookback(forChord: 16) == 8)
        #expect(TrailArrowHead.lookback(forChord: 90) == 45)
        #expect(TrailArrowHead.lookback(forChord: 1_000) == TrailArrowHead.maximumLookback)
        #expect(TrailArrowHead.lookback(forChord: .infinity) == TrailArrowHead.maximumLookback)
        #expect(TrailArrowHead.lookback(forChord: 0) == 1)
    }

    /// Width 12 at 200 % needs a 90 pt chord. On a curve with 3 pt spacing a fixed 32-point lookback
    /// (96 pt of path) does not reach it; the arrow must still show (review of PR #311).
    /// The chord grows with the arrow: width 12 at 200 % needs 90 pt (length 84 + half the width).
    @Test func chordGrowsWithTheArrowSize() throws {
        let short = trailLine(from: (0, 0), to: (60, 0), step: 3)
        #expect(TrailArrowHead(points: short, lineWidth: 12, scale: 2) == nil)
        #expect(TrailArrowHead(points: short, lineWidth: 12, scale: 1) != nil)
        let long = trailLine(from: (0, 0), to: (120, 0), step: 3)
        let head = try #require(TrailArrowHead(points: long, lineWidth: 12, scale: 2))
        #expect(head.tip.x - long[head.lineEndIndex].x >= 90)
    }

    /// After `StrokeTrail` thins a full buffer, the arrow is computed from the thinned points and stays valid.
    @Test func arrowSurvivesTrailCompaction() throws {
        var trail = StrokeTrail(maximumPoints: 8)
        for point in trailLine(from: (0, 0), to: (300, 0), step: 3) {
            trail.append(point)
        }
        #expect(trail.points.count <= 8)
        let head = try #require(TrailArrowHead(points: trail.points, lineWidth: 4, scale: 1))
        #expect(head.lineEndIndex < trail.points.count - 1)
        #expect(head.tip == trail.points[trail.points.count - 1])
        #expect(head.baseLeft.x < head.tip.x)
    }

    @Test func largeArrowOnATightCurveStillShows() throws {
        let radius = 60.0
        var points: [GesturePoint] = []
        var angle = 0.0
        while angle <= 3.0 {
            points.append(GesturePoint(
                x: 200 + radius * Foundation.cos(angle),
                y: 200 + radius * Foundation.sin(angle),
                timestamp: Double(points.count)
            ))
            angle += 3.0 / radius
        }
        let head = try #require(TrailArrowHead(points: points, lineWidth: 12, scale: 2))
        #expect(head.tip == points[points.count - 1])
        #expect(points.count - 1 - head.lineEndIndex > 32)
    }

    @Test func lineEndLiesBetweenAnchorAndTip() throws {
        let points = trailLine(from: (0, 0), to: (60, 45), step: 2)
        let head = try #require(TrailArrowHead(points: points, lineWidth: 4, scale: 1.2))
        let anchor = points[head.lineEndIndex]
        func distance(_ a: GesturePoint, _ b: GesturePoint) -> Double {
            ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
        }
        let along = distance(anchor, head.lineEnd) + distance(head.lineEnd, head.tip)
        #expect(abs(along - distance(anchor, head.tip)) < 1e-6)
    }
}

@Suite("Trail arrow head on recorded strokes (issue #303)")
struct TrailArrowHeadFixtureTests {
    /// Trail as the macOS overlay builds it: recorded points through `StrokeTrail`, head after each accepted point.
    private static func heads(for name: String) throws -> (trail: StrokeTrail, heads: [TrailArrowHead?]) {
        let fixture = try Fixtures.load(name)
        var trail = StrokeTrail()
        var heads: [TrailArrowHead?] = []
        for point in fixture.points where trail.append(point) {
            heads.append(TrailArrowHead(points: trail.points, lineWidth: 4, scale: 1))
        }
        return (trail, heads)
    }

    @Test func jitterNeverShowsAnArrow() throws {
        let (_, heads) = try Self.heads(for: "jitter")
        #expect(heads.allSatisfy { $0 == nil })
    }

    @Test(arguments: ["right", "left", "up", "down", "up_left", "up_right", "down_right", "up_down", "left_right", "right_left"])
    func finalArrowFollowsTheLastDirection(name: String) throws {
        let fixture = try Fixtures.load(name)
        let (trail, heads) = try Self.heads(for: name)
        let lastHead = try #require(heads.last)
        let head = try #require(lastHead)
        #expect(head.tip == trail.points.last)

        let midX = (head.baseLeft.x + head.baseRight.x) / 2
        let midY = (head.baseLeft.y + head.baseRight.y) / 2
        let vx = head.tip.x - midX
        let vy = head.tip.y - midY
        let length = (vx * vx + vy * vy).squareRoot()
        let unit: (Double, Double)
        switch try #require(fixture.expected.last) {
        case .right: unit = (1, 0)
        case .left: unit = (-1, 0)
        case .up: unit = (0, -1)
        case .down: unit = (0, 1)
        }
        let cosine = (vx * unit.0 + vy * unit.1) / length
        #expect(cosine > 0.7, "\(name): arrow direction (\(vx), \(vy))")
    }

    @Test(arguments: ["right_pause_right", "right_wobbly"])
    func arrowDoesNotJitter(name: String) throws {
        let (_, heads) = try Self.heads(for: name)
        var previous: (Double, Double)?
        for head in heads.compactMap({ $0 }) {
            let vx = head.tip.x - (head.baseLeft.x + head.baseRight.x) / 2
            let vy = head.tip.y - (head.baseLeft.y + head.baseRight.y) / 2
            let length = (vx * vx + vy * vy).squareRoot()
            let current = (vx / length, vy / length)
            if let previous {
                #expect(previous.0 * current.0 + previous.1 * current.1 > 0.866, "\(name)")
            }
            previous = current
        }
        #expect(previous != nil, "\(name) shows an arrow")
    }
}
