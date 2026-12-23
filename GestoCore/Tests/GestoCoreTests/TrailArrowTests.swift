import Foundation
import Testing
@testable import GestoCore

/// Points from `from` to `to` in steps of `step` points, including the end point. `timestamp` is the index.
private func line(from: (Double, Double), to: (Double, Double), step: Double = 3) -> [GesturePoint] {
    let dx = to.0 - from.0
    let dy = to.1 - from.1
    let distance = (dx * dx + dy * dy).squareRoot()
    var points: [GesturePoint] = []
    for index in 0...Int((distance / step).rounded(.down)) {
        let fraction = min(Double(index) * step / distance, 1)
        points.append(point(from.0 + dx * fraction, from.1 + dy * fraction, at: index))
    }
    if let last = points.last, (last.x, last.y) != to {
        points.append(point(to.0, to.1, at: points.count))
    }
    return points
}

private func point(_ x: Double, _ y: Double, at index: Int = 0) -> GesturePoint {
    GesturePoint(x: x, y: y, timestamp: Double(index))
}

@Suite("Trail arrow lying on the line")
struct TrailArrowTests {
    @Test func noArrowForFewerThanTwoPoints() {
        #expect(TrailArrow(points: [], lineWidth: 4, scale: 1, previousHeading: nil) == nil)
        #expect(TrailArrow(points: [point(1, 1)], lineWidth: 4, scale: 1, previousHeading: nil) == nil)
    }

    @Test func noArrowForInvalidWidthOrScale() {
        let points = line(from: (100, 100), to: (200, 100))
        for width in [0, -1, Double.nan, Double.infinity] {
            #expect(TrailArrow(points: points, lineWidth: width, scale: 1, previousHeading: nil) == nil, "width \(width)")
        }
        #expect(TrailArrow(points: points, lineWidth: 4, scale: 0, previousHeading: nil) == nil)
    }

    @Test func lengthFormula() {
        #expect(TrailArrow.length(lineWidth: 4, scale: 1) == 14)
        #expect(TrailArrow.length(lineWidth: 2, scale: 1) == 12)
        #expect(abs(TrailArrow.length(lineWidth: 12, scale: 1.4) - 58.8) < 1e-9)
    }

    @Test func theTipLiesOneLineWidthAheadOfTheLastPoint() throws {
        let points = line(from: (100, 100), to: (200, 100))
        let arrow = try #require(TrailArrow(points: points, lineWidth: 4, scale: 1, previousHeading: nil))
        #expect(arrow.heading == TrailArrow.Heading(dx: 1, dy: 0))
        #expect(abs(arrow.tip.x - 204) < 1e-9)
        #expect(abs(arrow.tip.y - 100) < 1e-9)
        #expect(abs(arrow.baseLeft.x - 190) < 1e-9)
        #expect(abs(arrow.baseRight.x - 190) < 1e-9)
        let sides = [arrow.baseLeft.y, arrow.baseRight.y].sorted()
        #expect(abs(sides[0] - (100 - 9.1)) < 1e-9)
        #expect(abs(sides[1] - (100 + 9.1)) < 1e-9)
    }

    @Test func theDirectionIsMeasuredAlongTheLineAcrossALongSegment() throws {
        let points = [point(0, 0), point(100, 0), point(100, 9)]
        let arrow = try #require(TrailArrow(points: points, lineWidth: 4, scale: 1, previousHeading: nil))
        let distance = (3.0 * 3 + 9 * 9).squareRoot()
        #expect(abs(arrow.heading.dx - 3 / distance) < 1e-9)
        #expect(abs(arrow.heading.dy - 9 / distance) < 1e-9)
    }

    @Test func withoutANewDirectionTheArrowKeepsTheOldOne() throws {
        let short = [point(0, 0), point(3, 0)]
        let down = TrailArrow.Heading(dx: 0, dy: 1)
        #expect(TrailArrow(points: short, lineWidth: 4, scale: 1, previousHeading: nil) == nil)
        let arrow = try #require(TrailArrow(points: short, lineWidth: 4, scale: 1, previousHeading: down))
        #expect(arrow.heading == down)
        #expect(arrow.tip == point(3, 4))
    }

    /// Thinning keeps the newest points, so the arrow of a full trail does not move when it is thinned out.
    @Test func thinningDoesNotTurnTheArrow() throws {
        var trail = StrokeTrail(maximumPoints: 64)
        for index in 0..<64 {
            let angle = Double(index) * 0.1
            trail.append(point(40 * Foundation.cos(angle), 40 * Foundation.sin(angle), at: index))
        }
        let full = trail.points
        #expect(full.count == 64)
        let next = point(40 * Foundation.cos(6.4), 40 * Foundation.sin(6.4), at: 64)
        trail.append(next)
        #expect(trail.points.count < 64)
        let thinned = try #require(TrailArrow(points: trail.points, lineWidth: 4, scale: 1, previousHeading: nil))
        let whole = try #require(TrailArrow(points: full + [next], lineWidth: 4, scale: 1, previousHeading: nil))
        #expect(thinned == whole)
    }

    /// A long line, then more tiny steps than the lookback: nothing to measure from within reach.
    @Test func theSearchBackIsBounded() {
        var points = line(from: (0, 0), to: (300, 0))
        for index in 1...TrailArrow.maximumLookback {
            points.append(point(300 + Double(index) * 0.1, 0, at: points.count))
        }
        #expect(TrailArrow(points: points, lineWidth: 4, scale: 1, previousHeading: nil) == nil)
    }

    /// The first arrow needs a 9 pt chord, so hand jitter at the start shows none. Later 5 pt are enough.
    @Test func theFirstArrowNeedsALongerChordThanTheFollowingOnes() throws {
        // 12 pt along the line, 8.5 pt straight.
        let bent = [point(0, 0), point(6, 0), point(6, 6)]
        #expect(TrailArrow(points: bent, lineWidth: 4, scale: 1, previousHeading: nil) == nil)
        let up = TrailArrow.Heading(dx: 0, dy: -1)
        let arrow = try #require(TrailArrow(points: bent, lineWidth: 4, scale: 1, previousHeading: up))
        #expect(arrow.heading != up)
    }

    /// Circle of 8 pt across: no point of it is 12 pt away, the arrow still turns with every step.
    @Test func theArrowTurnsAtEveryStepOfATinyCircle() throws {
        let points = Self.circle(radius: 4, count: 40)
        var heading = TrailArrow.Heading(dx: 1, dy: 0)
        for count in 5...points.count {
            let arrow = try #require(TrailArrow(
                points: Array(points.prefix(count)), lineWidth: 4, scale: 1, previousHeading: heading
            ))
            let turn = heading.dx * arrow.heading.dx + heading.dy * arrow.heading.dy
            if count > 5 { #expect(turn < 0.95, "step \(count)") }
            heading = arrow.heading
        }
    }

    @Test func theArrowLagsAtMostFiftyDegreesOnACircleOfRadiusEight() throws {
        let points = Self.circle(radius: 8, count: 40)
        for count in 6...points.count {
            let arrow = try #require(TrailArrow(
                points: Array(points.prefix(count)), lineWidth: 4, scale: 1, previousHeading: nil
            ))
            let tip = points[count - 1]
            // Tangent of the circle around the origin, in the direction of travel.
            let radius = (tip.x * tip.x + tip.y * tip.y).squareRoot()
            let cosine = arrow.heading.dx * (-tip.y / radius) + arrow.heading.dy * (tip.x / radius)
            #expect(cosine > Foundation.cos(50 * Double.pi / 180), "step \(count)")
        }
    }

    @Test func anExactReversalKeepsTheArrowThenFlipsIt() throws {
        var points = line(from: (0, 0), to: (99, 0))
        var heading: TrailArrow.Heading?
        var directions: [Double] = []
        for x in [96.0, 93, 90, 87] {
            points.append(point(x, 0, at: points.count))
            let arrow = try #require(TrailArrow(points: points, lineWidth: 4, scale: 1, previousHeading: heading
                ?? TrailArrow.Heading(dx: 1, dy: 0)))
            heading = arrow.heading
            directions.append(arrow.heading.dx)
        }
        #expect(directions == [1, 1, -1, -1])
    }

    @Test(arguments: [1.0, 2, 4, 8, 12], [0.5, 1, 2])
    func theRoundEndOfTheLineStaysInsideTheArrow(width: Double, scale: Double) throws {
        let points = line(from: (0, 0), to: (200, 0))
        let arrow = try #require(TrailArrow(points: points, lineWidth: width, scale: scale, previousHeading: nil))
        let centre = points[points.count - 1]
        let corners = [arrow.tip, arrow.baseLeft, arrow.baseRight]
        for index in 0..<3 {
            let a = corners[index], b = corners[(index + 1) % 3], other = corners[(index + 2) % 3]
            let length = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
            func side(_ p: GesturePoint) -> Double {
                ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / length
            }
            // Same side as the third corner, at least the radius of the round end away from the edge.
            #expect(side(centre) * (side(other) > 0 ? 1 : -1) >= width / 2, "edge \(index)")
        }
    }

    /// Points on a circle around the origin, 3 pt apart.
    private static func circle(radius: Double, count: Int) -> [GesturePoint] {
        let step = 2 * Foundation.asin(1.5 / radius)
        return (0..<count).map {
            point(radius * Foundation.cos(Double($0) * step), radius * Foundation.sin(Double($0) * step), at: $0)
        }
    }
}

@Suite("Trail arrow on recorded strokes")
struct TrailArrowRecordedStrokeTests {
    /// Trail as the overlay builds it: recorded points through `StrokeTrail`, the arrow after each accepted point,
    /// with the heading of the arrow before.
    private static func arrows(for name: String) throws -> (trail: StrokeTrail, arrows: [TrailArrow?]) {
        let fixture = try Fixtures.load(name)
        var trail = StrokeTrail()
        var arrows: [TrailArrow?] = []
        var heading: TrailArrow.Heading?
        for point in fixture.points where trail.append(point) {
            let arrow = TrailArrow(points: trail.points, lineWidth: 4, scale: 1, previousHeading: heading)
            heading = arrow?.heading
            arrows.append(arrow)
        }
        return (trail, arrows)
    }

    @Test func jitterNeverShowsAnArrow() throws {
        let (_, arrows) = try Self.arrows(for: "jitter")
        #expect(arrows.allSatisfy { $0 == nil })
    }

    @Test(arguments: ["right", "left", "up", "down", "up_left", "up_right", "down_right", "up_down", "left_right", "right_left"])
    func theFinalArrowFollowsTheLastDirection(name: String) throws {
        let fixture = try Fixtures.load(name)
        let (_, arrows) = try Self.arrows(for: name)
        // Two steps: the Linux toolchain cannot require a doubly optional value at once.
        let last = try #require(arrows.last)
        let arrow = try #require(last)
        let unit: (Double, Double)
        switch try #require(fixture.expected.last) {
        case .right: unit = (1, 0)
        case .left: unit = (-1, 0)
        case .up: unit = (0, -1)
        case .down: unit = (0, 1)
        }
        let cosine = arrow.heading.dx * unit.0 + arrow.heading.dy * unit.1
        #expect(cosine > 0.7, "\(name): arrow direction (\(arrow.heading.dx), \(arrow.heading.dy))")
    }

    @Test(arguments: ["right_pause_right", "right_wobbly"])
    func theArrowDoesNotJitter(name: String) throws {
        let (_, arrows) = try Self.arrows(for: name)
        var previous: TrailArrow.Heading?
        for arrow in arrows.compactMap({ $0 }) {
            if let previous {
                #expect(previous.dx * arrow.heading.dx + previous.dy * arrow.heading.dy > 0.866, "\(name)")
            }
            previous = arrow.heading
        }
        #expect(previous != nil, "\(name) shows an arrow")
    }
}
