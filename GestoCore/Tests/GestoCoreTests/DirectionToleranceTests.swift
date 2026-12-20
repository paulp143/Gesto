import Testing
@testable import GestoCore

@Suite("Direction tolerance (issue #177)")
struct DirectionToleranceTests {
    @Test func sliderPositionsOfTheNamedValues() {
        let expected: [(Int, Double)] = [(5, 0), (10, 0.25), (20, 0.5), (40, 0.75), (80, 1)]
        for (points, position) in expected {
            #expect(abs(DirectionTolerance.sliderPosition(forPoints: points) - position) < 1e-9, "\(points)")
        }
    }

    @Test func snapsOntoTheNamedStepsWithinTheRadius() {
        for step in DirectionTolerance.Step.allCases {
            let exact = DirectionTolerance.sliderPosition(forPoints: step.points)
            for offset in [-0.024, -0.01, 0, 0.01, 0.024] {
                #expect(DirectionTolerance.snapTarget(forSliderPosition: exact + offset) == step, "\(step) \(offset)")
                #expect(abs(DirectionTolerance.snappedPosition(exact + offset) - exact) < 1e-12, "\(step) \(offset)")
            }
        }
    }

    @Test func doesNotSnapOutsideTheRadius() {
        for position in [0, 0.1, 0.25 + 0.026, 0.5 - 0.026, 0.75 + 0.03, 0.9, 1] {
            #expect(DirectionTolerance.snapTarget(forSliderPosition: position) == nil, "\(position)")
            #expect(DirectionTolerance.snappedPosition(position) == position, "\(position)")
        }
    }

    @Test func radiusBoundaryAndSeparation() {
        #expect(DirectionTolerance.snapRadius == 0.025)
        let exact = DirectionTolerance.Step.allCases.map { DirectionTolerance.sliderPosition(forPoints: $0.points) }
        for (a, b) in zip(exact, exact.dropFirst()) {
            #expect(b - a > 2 * DirectionTolerance.snapRadius)
        }
        for (step, position) in zip(DirectionTolerance.Step.allCases, exact) {
            #expect(DirectionTolerance.snapTarget(forSliderPosition: position + DirectionTolerance.snapRadius - 1e-9) == step)
            #expect(DirectionTolerance.snapTarget(forSliderPosition: position - DirectionTolerance.snapRadius + 1e-9) == step)
            #expect(DirectionTolerance.snapTarget(forSliderPosition: position + DirectionTolerance.snapRadius + 1e-9) == nil)
            #expect(DirectionTolerance.snapTarget(forSliderPosition: position - DirectionTolerance.snapRadius - 1e-9) == nil)
        }
    }

    @Test func outOfRangePositionsDoNotSnapAndStayUnchanged() {
        for position in [-0.5, -0.1, 1.1, 1.5, -Double.infinity] {
            #expect(DirectionTolerance.snapTarget(forSliderPosition: position) == nil, "\(position)")
            #expect(DirectionTolerance.snappedPosition(position) == position, "\(position)")
        }
        #expect(DirectionTolerance.snappedPosition(.nan).isNaN)
    }

    @Test func snappingIsIdempotent() {
        for position in stride(from: 0.0, through: 1.0, by: 0.001) {
            let once = DirectionTolerance.snappedPosition(position)
            #expect(DirectionTolerance.snappedPosition(once) == once, "\(position)")
        }
    }

    @Test func nonFinitePositionsNeverSnap() {
        #expect(DirectionTolerance.snapTarget(forSliderPosition: .nan) == nil)
        #expect(DirectionTolerance.snapTarget(forSliderPosition: .infinity) == nil)
        #expect(DirectionTolerance.snappedPosition(.infinity) == .infinity)
    }

    @Test func snappedPositionsRoundTripToTheNamedPoints() {
        for step in DirectionTolerance.Step.allCases {
            let position = DirectionTolerance.snappedPosition(DirectionTolerance.sliderPosition(forPoints: step.points) + 0.02)
            #expect(DirectionTolerance.points(forSliderPosition: position) == step.points)
        }
    }

    @Test func sliderPositionClampsItsInput() {
        #expect(DirectionTolerance.sliderPosition(forPoints: 1) == 0)
        #expect(DirectionTolerance.sliderPosition(forPoints: 500) == 1)
    }

    @Test func roundTripsEveryWholeValue() {
        for points in DirectionTolerance.range {
            let position = DirectionTolerance.sliderPosition(forPoints: points)
            #expect(DirectionTolerance.points(forSliderPosition: position) == points, "\(points)")
        }
    }

    @Test func roundTripsThroughTheThousandStepLinuxScale() {
        // The GTK scale runs 0...1000, so the position is rounded to three decimals on the way.
        for points in DirectionTolerance.range {
            let scaled = (DirectionTolerance.sliderPosition(forPoints: points) * 1000).rounded() / 1000
            #expect(DirectionTolerance.points(forSliderPosition: scaled) == points, "\(points)")
        }
    }

    @Test func nonFinitePositionTakesTheDefault() {
        #expect(DirectionTolerance.points(forSliderPosition: .nan) == 20)
        #expect(DirectionTolerance.points(forSliderPosition: .infinity) == 20)
        #expect(DirectionTolerance.points(forSliderPosition: -.infinity) == 20)
    }

    @Test func outOfRangePositionsAreClamped() {
        #expect(DirectionTolerance.points(forSliderPosition: -1) == 5)
        #expect(DirectionTolerance.points(forSliderPosition: 2) == 80)
    }

    @Test func stepsHaveExactValues() {
        #expect(DirectionTolerance.Step.allCases.map(\.points) == [10, 20, 40])
        #expect(DirectionTolerance.step(forPoints: 10) == .low)
        #expect(DirectionTolerance.step(forPoints: 20) == .medium)
        #expect(DirectionTolerance.step(forPoints: 40) == .high)
        #expect(DirectionTolerance.step(forPoints: 25) == nil)
    }

    @Test func defaultIsTheMediumStep() {
        #expect(DirectionTolerance.defaultPoints == DirectionTolerance.Step.medium.points)
        #expect(DirectionTolerance.defaultPoints == Int(RecognizerConfiguration.defaultMinimumSegmentLength))
    }

    @Test func clampedStaysInRange() {
        #expect(DirectionTolerance.clamped(3) == 5)
        #expect(DirectionTolerance.clamped(200) == 80)
        #expect(DirectionTolerance.clamped(33) == 33)
    }
}
