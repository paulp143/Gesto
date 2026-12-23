import Foundation
import GestoAgentProtocol
import GestoCore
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

    /// The trail keeps a bounded number of points and thins them out; the picture must still match.
    @Test(arguments: [TrailPlannerTests.arrowOnly, TrailPlannerTests.glowing])
    func thinningOutAVeryLongStrokeRepaintsIt(effects: TrailEffectsMessage) throws {
        let long = (0...(StrokeTrail.defaultMaximumPoints + 200)).map { (Double($0 % 60) * 4 + 20, Double($0 / 60) * 8 + Double($0 % 7) + 20) }
        try checkRaster(long, effects: effects)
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
        // One line width ahead of the pointer; the line runs through the arrow to the pointer.
        #expect(repaint.arrow?.prefix(2) == [64, 0])
        #expect(repaint.coordinates == [0, 0, 60, 0])
    }

    /// A circle of 10 pixels across, three turns: the arrow lies across its own line all the time.
    @Test(arguments: [TrailPlannerTests.arrowOnly, TrailPlannerTests.large, TrailPlannerTests.glowing])
    func aTightCircleLeavesNothingBehind(effects: TrailEffectsMessage) throws {
        var circle: [(Double, Double)] = []
        for step in 0...40 {
            let angle: Double = Double(step) * 0.6
            circle.append((200 + 5 * cos(angle), 200 + 5 * sin(angle)))
        }
        try checkRaster([(150, 200)] + circle, effects: effects)
    }

    @Test func anExactReversalLeavesNothingBehind() throws {
        let there = (0...30).map { (Double(100 + $0 * 3), 100.0) }
        let back = (1...30).map { (Double(190 - $0 * 3), 100.0) }
        try checkRaster(there + back, effects: Self.arrowOnly)
    }

    @Test func aNewStrokeDoesNotInheritTheArrowDirection() throws {
        var planner = TrailPlanner(lineWidth: 4, effects: Self.arrowOnly)
        planner.begin(x: 0, y: 0)
        _ = planner.add(x: 60, y: 0)
        planner.begin(x: 0, y: 0)
        let repaintResult = planner.add(x: 5, y: 0)
        let repaint = try #require(repaintResult)
        #expect(repaint.arrow == nil)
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
        // Only the pixels near each part, or the test would take seconds and starve the other tests of the run.
        let reach = width / 2 + repaint.glowRadius
        var start = 0
        for length in repaint.runLengths {
            for index in start..<(start + Int(length) - 1) {
                let a = (repaint.coordinates[2 * index], repaint.coordinates[2 * index + 1])
                let b = (repaint.coordinates[2 * index + 2], repaint.coordinates[2 * index + 3])
                fill(area, [a, b], reach) { distance($0, a, b) <= reach }
            }
            start += Int(length)
        }
        if let arrow = repaint.arrow {
            let corners = (0..<3).map { (arrow[2 * $0], arrow[2 * $0 + 1]) }
            fill(area, corners, repaint.glowRadius) { point in
                let sides = (0..<3).map { index in
                    let a = corners[index], b = corners[(index + 1) % 3]
                    return (b.0 - a.0) * (point.1 - a.1) - (b.1 - a.1) * (point.0 - a.0)
                }
                if sides.allSatisfy({ $0 >= 0 }) || sides.allSatisfy({ $0 <= 0 }) { return true }
                return (0..<3).contains {
                    distance(point, corners[$0], corners[($0 + 1) % 3]) <= repaint.glowRadius
                }
            }
        }
    }

    /// Sets the pixels of `area` around `points` (widened by `reach`) that `hits` accepts.
    private mutating func fill(
        _ area: DeviceRect, _ points: [(Double, Double)], _ reach: Double, _ hits: ((Double, Double)) -> Bool
    ) {
        let xs = points.map(\.0), ys = points.map(\.1)
        let fromX = max(0, area.x, Int((xs.min()! - reach).rounded(.down)))
        let toX = min(area.x + area.width, Int((xs.max()! + reach).rounded(.up)))
        let fromY = max(0, area.y, Int((ys.min()! - reach).rounded(.down)))
        let toY = min(area.y + area.height, Int((ys.max()! + reach).rounded(.up)))
        guard fromX < toX, fromY < toY else { return }
        for y in fromY..<toY {
            for x in fromX..<toX where hits((Double(x) + 0.5, Double(y) + 0.5)) {
                covered.insert(y * 10_000 + x)
            }
        }
    }
}

private func distance(_ p: (Double, Double), _ a: (Double, Double), _ b: (Double, Double)) -> Double {
    let dx = b.0 - a.0, dy = b.1 - a.1
    let length = dx * dx + dy * dy
    let t = length == 0 ? 0 : min(1, max(0, ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / length))
    return ((p.0 - a.0 - t * dx) * (p.0 - a.0 - t * dx) + (p.1 - a.1 - t * dy) * (p.1 - a.1 - t * dy)).squareRoot()
}
