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
}
