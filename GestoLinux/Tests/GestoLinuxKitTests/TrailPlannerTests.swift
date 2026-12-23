import Foundation
import GestoAgentProtocol
import Testing
@testable import GestoLinuxKit

@Suite("Trail planner")
struct TrailPlannerTests {
    private func planner(width: Double = 4, effects: TrailEffectsMessage = .none) -> TrailPlanner {
        TrailPlanner(lineWidth: width, effects: effects)
    }

    @Test func withoutEffectsEveryStoredPointIsOneSegment() throws {
        var planner = planner()
        planner.begin(x: 10, y: 10)
        let firstResult = planner.add(x: 20, y: 10)
        let first = try #require(firstResult)
        #expect(!first.replacesArea)
        #expect(first.coordinates == [10, 10, 20, 10])
        #expect(first.runLengths == [2])
        #expect(first.arrow == nil)
        #expect(first.glowRadius == 0)
        let secondResult = planner.add(x: 20, y: 30)
        let second = try #require(secondResult)
        #expect(second.coordinates == [20, 10, 20, 30])
    }

    @Test func aPointCloserThanThreePixelsIsNotDrawn() {
        var planner = planner()
        planner.begin(x: 10, y: 10)
        #expect(planner.add(x: 12, y: 10) == nil)
    }

    @Test func theAreaHoldsTheSegmentWithItsWidth() throws {
        var planner = planner(width: 8)
        planner.begin(x: 100, y: 100)
        let repaintResult = planner.add(x: 140, y: 100)
        let repaint = try #require(repaintResult)
        #expect(repaint.area.x <= 96 && repaint.area.y <= 96)
        #expect(repaint.area.x + repaint.area.width >= 144)
        #expect(repaint.area.y + repaint.area.height >= 104)
    }

    @Test func nothingIsDrawnBeforeTheStrokeBegins() {
        var planner = planner()
        #expect(planner.add(x: 50, y: 50) == nil)
    }

    // MARK: Arrow and glow: the parts painted one by one give the whole picture.

    private static let arrowOnly = TrailEffectsMessage(showsGlow: false, showsArrow: true, arrowPercent: 100)
    private static let large = TrailEffectsMessage(showsGlow: false, showsArrow: true, arrowPercent: 200)

    /// Runs `points` through a planner, painting every repaint into one raster, and compares it with the raster of
    /// the whole final line painted at once.
    private func checkRaster(
        _ points: [(Double, Double)], width: Double = 4, effects: TrailEffectsMessage
    ) throws {
        var planner = TrailPlanner(lineWidth: width, effects: effects)
        planner.begin(x: points[0].0, y: points[0].1)
        var raster = Raster(width: width)
        for point in points.dropFirst() {
            if let repaint = planner.add(x: point.0, y: point.1) { raster.paint(repaint) }
        }
        var whole = Raster(width: width)
        whole.paint(planner.whole())
        #expect(raster.covered == whole.covered, "painted in parts differs from painted at once")
    }

    /// A circle that crosses itself and turns back, one point every few pixels.
    private var tangledPath: [(Double, Double)] {
        var points: [(Double, Double)] = []
        for step in 0...80 {
            let angle = Double(step) / 40 * 2 * .pi
            points.append((200 + 60 * cos(angle), 200 + 60 * sin(angle * 2)))
        }
        for step in 0...20 { points.append((260 - Double(step) * 6, 200)) }
        return points
    }

    @Test(arguments: [TrailPlannerTests.arrowOnly, TrailPlannerTests.large])
    func theArrowLeavesNothingBehind(effects: TrailEffectsMessage) throws {
        try checkRaster(tangledPath, effects: effects)
        try checkRaster(tangledPath, width: 12, effects: effects)
    }

    @Test func aReversalKeepsThePictureRight() throws {
        let there = (0...30).map { (Double(100 + $0 * 4), 100.0) }
        let back = (0...30).map { (Double(220 - $0 * 4), 101.0) }
        try checkRaster(there + back, effects: Self.arrowOnly)
    }

    private static let glowing = TrailEffectsMessage(showsGlow: true, showsArrow: true, arrowPercent: 100)
    private static let glowOnly = TrailEffectsMessage(showsGlow: true, showsArrow: false, arrowPercent: 100)

    @Test(arguments: [TrailPlannerTests.glowing, TrailPlannerTests.glowOnly])
    func theGlowLeavesNothingBehind(effects: TrailEffectsMessage) throws {
        try checkRaster(tangledPath, effects: effects)
    }

    @Test func theAreaHoldsTheWholeGlow() throws {
        var planner = TrailPlanner(lineWidth: 4, effects: Self.glowOnly)
        planner.begin(x: 100, y: 100)
        let repaintResult = planner.add(x: 140, y: 100)
        let repaint = try #require(repaintResult)
        #expect(repaint.glowRadius == 6)
        #expect(repaint.area.y <= 100 - 2 - 6)
        #expect(repaint.area.y + repaint.area.height >= 100 + 2 + 6)
    }

    /// The trail keeps at most 512 points and drops every second one; the picture must still match.
    @Test func thinningOutAVeryLongStrokeRepaintsIt() throws {
        let long = (0...700).map { (Double($0 % 60) * 4 + 20, Double($0 / 60) * 8 + Double($0 % 7) + 20) }
        try checkRaster(long, effects: Self.arrowOnly)
    }

    @Test func aShortLineHasNoArrow() throws {
        var planner = TrailPlanner(lineWidth: 4, effects: Self.arrowOnly)
        planner.begin(x: 0, y: 0)
        let repaintResult = planner.add(x: 5, y: 0)
        let repaint = try #require(repaintResult)
        #expect(repaint.arrow == nil)
    }

    @Test func aLongEnoughLineHasTheArrowAtThePointer() throws {
        var planner = TrailPlanner(lineWidth: 4, effects: Self.arrowOnly)
        planner.begin(x: 0, y: 0)
        let repaintResult = planner.add(x: 60, y: 0)
        let repaint = try #require(repaintResult)
        #expect(repaint.replacesArea)
        #expect(repaint.arrow?.prefix(2) == [60, 0])
        // The line stops at the base of the arrow, not at the tip.
        #expect(repaint.coordinates.dropLast().last! < 60)
    }
}

/// A coarse picture of what the C layer draws: a pixel is set if it lies within half the line width of a run, or in
/// the arrow. A repaint with `replacesArea` clears its area first.
private struct Raster {
    let width: Double
    private(set) var covered: Set<Int> = []

    mutating func paint(_ repaint: TrailRepaint) {
        let area = repaint.area
        if repaint.replacesArea {
            covered = covered.filter { key in
                let x = key % 10_000, y = key / 10_000
                return x < area.x || x >= area.x + area.width || y < area.y || y >= area.y + area.height
            }
        }
        for y in max(0, area.y)..<max(0, area.y + area.height) {
            for x in max(0, area.x)..<max(0, area.x + area.width) where hits(repaint, Double(x) + 0.5, Double(y) + 0.5) {
                covered.insert(y * 10_000 + x)
            }
        }
    }

    private func hits(_ repaint: TrailRepaint, _ x: Double, _ y: Double) -> Bool {
        var start = 0
        for length in repaint.runLengths {
            for index in start..<(start + Int(length) - 1) {
                let a = (repaint.coordinates[2 * index], repaint.coordinates[2 * index + 1])
                let b = (repaint.coordinates[2 * index + 2], repaint.coordinates[2 * index + 3])
                if distance((x, y), a, b) <= width / 2 + repaint.glowRadius { return true }
            }
            start += Int(length)
        }
        if let arrow = repaint.arrow {
            func side(_ i: Int, _ j: Int) -> Double {
                (arrow[2 * j] - arrow[2 * i]) * (y - arrow[2 * i + 1]) - (arrow[2 * j + 1] - arrow[2 * i + 1]) * (x - arrow[2 * i])
            }
            let sides = [side(0, 1), side(1, 2), side(2, 0)]
            if sides.allSatisfy({ $0 >= 0 }) || sides.allSatisfy({ $0 <= 0 }) { return true }
            let corners = (0..<3).map { (arrow[2 * $0], arrow[2 * $0 + 1]) }
            for index in 0..<3 where distance((x, y), corners[index], corners[(index + 1) % 3]) <= repaint.glowRadius {
                return true
            }
        }
        return false
    }

    private func distance(_ p: (Double, Double), _ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let dx = b.0 - a.0, dy = b.1 - a.1
        let length = dx * dx + dy * dy
        let t = length == 0 ? 0 : min(1, max(0, ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / length))
        return ((p.0 - a.0 - t * dx) * (p.0 - a.0 - t * dx) + (p.1 - a.1 - t * dy) * (p.1 - a.1 - t * dy)).squareRoot()
    }
}
