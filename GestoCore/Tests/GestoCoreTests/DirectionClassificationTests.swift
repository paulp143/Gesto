import Testing
@testable import GestoCore

@Suite("Direction classification")
struct DirectionClassificationTests {
    let ratio = RecognizerConfiguration.default.unambiguousRatio // ≈ 0.7002 (35°)

    func classify(_ dx: Double, _ dy: Double, previous: Direction? = nil, ratio: Double? = nil) -> Direction {
        GestureRecognizer.classify(dx: dx, dy: dy, previous: previous, unambiguousRatio: ratio ?? self.ratio)
    }

    @Test(arguments: [
        (20.0, 0.0, Direction.right),
        (-20, 0, .left),
        (0, -20, .up),
        (0, 20, .down),
    ] as [(Double, Double, Direction)])
    func axisAlignedVectors(dx: Double, dy: Double, expected: Direction) {
        #expect(classify(dx, dy) == expected)
    }

    @Test func clearlyHorizontalDiagonal() {
        #expect(classify(20, 10) == .right)
    }

    @Test func clearlyVerticalDiagonal() {
        #expect(classify(10, -20) == .up)
    }

    @Test func ambiguousWithoutPreviousUsesDominantX() {
        #expect(classify(20, 18) == .right)
    }

    @Test func ambiguousWithoutPreviousUsesDominantY() {
        #expect(classify(18, 20) == .down)
    }

    @Test func ambiguousTieGoesHorizontal() {
        #expect(classify(20, 20) == .right)
        #expect(classify(-20, -20) == .left)
    }

    @Test func ambiguousKeepsPreviousHorizontal() {
        #expect(classify(18, 20, previous: .right) == .right)
    }

    @Test func ambiguousKeepsPreviousVertical() {
        #expect(classify(20, 18, previous: .down) == .down)
    }

    @Test func ambiguousIgnoresNonCandidatePrevious() {
        #expect(classify(20, 18, previous: .up) == .right)
    }

    @Test func zeroToleranceHasNoBand() {
        #expect(classify(20, 19, ratio: 1) == .right)
        #expect(classify(19, 20, ratio: 1) == .down)
    }

    @Test func previousDoesNotOverrideUnambiguous() {
        #expect(classify(0, 20, previous: .right) == .down)
    }
}
