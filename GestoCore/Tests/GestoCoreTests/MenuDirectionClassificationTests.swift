import Foundation
import Testing
@testable import GestoCore

@Suite("Menu direction classification")
struct MenuDirectionClassificationTests {
    let classifier = MenuDirectionClassifier()
    let boundaryRatio = MenuDirectionConfiguration.boundaryRatio

    /// Vector of length 100 at the mathematical angle `degrees` (counter-clockwise from "right").
    /// Screen `y` grows downward, so `dy` is negated.
    func vector(_ degrees: Double) -> (dx: Double, dy: Double) {
        let radians = degrees * Double.pi / 180
        return (100 * cos(radians), -100 * sin(radians))
    }

    func classify(_ dx: Double, _ dy: Double, previous: MenuDirection? = nil) -> MenuDirection? {
        classifier.classify(dx: dx, dy: dy, previous: previous)
    }

    func classify(angle: Double, previous: MenuDirection? = nil) -> MenuDirection? {
        let v = vector(angle)
        return classify(v.dx, v.dy, previous: previous)
    }

    @Test(arguments: [
        (0.0, -100.0, MenuDirection.up),
        (100, -100, .upRight),
        (100, 0, .right),
        (100, 100, .downRight),
        (0, 100, .down),
        (-100, 100, .downLeft),
        (-100, 0, .left),
        (-100, -100, .upLeft),
    ] as [(Double, Double, MenuDirection)])
    func eightDirections(dx: Double, dy: Double, expected: MenuDirection) {
        #expect(classify(dx, dy) == expected)
    }

    @Test(arguments: [
        (0.0, MenuDirection.right),
        (45, .upRight),
        (90, .up),
        (135, .upLeft),
        (180, .left),
        (225, .downLeft),
        (270, .down),
        (315, .downRight),
    ] as [(Double, MenuDirection)])
    func sectorCenters(angle: Double, expected: MenuDirection) {
        #expect(classify(angle: angle) == expected)
    }

    @Test(arguments: [
        (20.0, nil, MenuDirection.right),
        (20, .right, .right),
        (20, .upRight, .upRight),
        (20, .up, .right),
        (20, .downRight, .right),
        (25, nil, .upRight),
        (25, .right, .right),
        (25, .upRight, .upRight),
        (25, .up, .upRight),
        (25, .downRight, .upRight),
        (65, nil, .upRight),
        (65, .right, .upRight),
        (65, .upRight, .upRight),
        (65, .up, .up),
        (65, .downRight, .upRight),
        (70, nil, .up),
        (70, .right, .up),
        (70, .upRight, .upRight),
        (70, .up, .up),
        (70, .downRight, .up),
    ] as [(Double, MenuDirection?, MenuDirection)])
    func bandsAroundFirstQuadrantBoundaries(angle: Double, previous: MenuDirection?, expected: MenuDirection) {
        #expect(classify(angle: angle, previous: previous) == expected)
    }

    /// All eight boundaries: A is the sector centered at `center`, B the one at `center + 45`.
    @Test(arguments: Array(0..<8))
    func allEightBoundaries(index: Int) {
        let center = Double(index) * 45
        let boundary = center + 22.5
        let a = classify(angle: center)
        let b = classify(angle: center + 45)
        #expect(a != nil && b != nil && a != b)

        // Outside the band: clear decision, previous is irrelevant.
        #expect(classify(angle: boundary - 2) == a)
        #expect(classify(angle: boundary + 2) == b)
        // Inside the band: previous is kept.
        #expect(classify(angle: boundary - 2, previous: b) == b)
        #expect(classify(angle: boundary + 2, previous: a) == a)
        // Outside the band (±6°): previous does not override.
        #expect(classify(angle: boundary - 6, previous: b) == a)
        #expect(classify(angle: boundary + 6, previous: a) == b)
    }

    @Test func exactBoundaryAt22Point5GoesToMainDirection() {
        #expect(classify(100, -(100 * boundaryRatio)) == .right)
    }

    @Test func exactBoundaryAt67Point5GoesToMainDirection() {
        #expect(classify(100 * boundaryRatio, -100) == .up)
    }

    @Test func bandEdgesAreInclusive() {
        let configuration = MenuDirectionConfiguration.default
        #expect(classify(100, -(100 * configuration.cardinalRatio), previous: .upRight) == .right)
        #expect(classify(100, -(100 * configuration.diagonalRatio), previous: .right) == .upRight)
    }

    @Test(arguments: [
        (1.0, -100.0, MenuDirection.up),
        (-1, -100, .up),
        (100, 1e-4, .right),
        (100, -1e-4, .right),
        (-0.0, 50, .down),
        (50, -0.0, .right),
    ] as [(Double, Double, MenuDirection)])
    func nearAxisAndSignedZero(dx: Double, dy: Double, expected: MenuDirection) {
        #expect(classify(dx, dy) == expected)
    }

    @Test func previousOutsideCandidatesDoesNotOverride() {
        // 16.7° below the horizontal: inside the main-direction core.
        #expect(classify(100, 30, previous: .upRight) == .right)
        // 21.8° below the horizontal: inside the band, candidates are right and downRight.
        #expect(classify(100, 40, previous: .upRight) == .right)
    }

    @Test(arguments: [
        (19.99, 0.0, nil),
        (20, 0, MenuDirection.right),
        (12, 16, .downRight),
        (12, 15.99, nil),
        (15, -15, .upRight),
        (14, -14, nil),
    ] as [(Double, Double, MenuDirection?)])
    func minimumLength(dx: Double, dy: Double, expected: MenuDirection?) {
        #expect(classify(dx, dy) == expected)
    }

    @Test func customMinimumLength() {
        let wide = MenuDirectionClassifier(configuration: MenuDirectionConfiguration(minimumLength: 50))
        #expect(wide.classify(dx: 40, dy: 0, previous: nil) == nil)
        #expect(wide.classify(dx: 50, dy: 0, previous: nil) == .right)
    }

    @Test func minimumLengthBeatsPrevious() {
        #expect(classify(5, 0, previous: .right) == nil)
    }

    @Test(arguments: [
        (0.0, 0.0),
        (.nan, 0),
        (0, .nan),
        (.nan, .nan),
        (.infinity, 0),
        (0, -.infinity),
        (.infinity, .infinity),
        (-.infinity, .nan),
    ] as [(Double, Double)])
    func degenerateVectorsProduceNoDirection(dx: Double, dy: Double) {
        #expect(classify(dx, dy) == nil)
    }

    @Test func largeFiniteVectors() {
        #expect(classify(1e200, -1e200) == .upRight)
        #expect(classify(.greatestFiniteMagnitude, 0) == .right)
    }

    @Test func zeroToleranceHasNoBand() {
        let strict = MenuDirectionClassifier(configuration: MenuDirectionConfiguration(boundaryTolerance: 0))
        #expect(strict.classify(dx: 100, dy: -41, previous: .upRight) == .right)
        #expect(strict.classify(dx: 100, dy: -42, previous: .right) == .upRight)
        #expect(strict.classify(dx: 41, dy: -100, previous: .upRight) == .up)
        #expect(strict.classify(dx: 42, dy: -100, previous: .up) == .upRight)
    }

    @Test func originToPointVariant() {
        let origin = GesturePoint(x: 10, y: 10, timestamp: 0)
        let point = GesturePoint(x: 110, y: -90, timestamp: 0.008)
        #expect(classifier.classify(from: origin, to: point, previous: nil) == .upRight)
    }

    /// AK 2: inside the main-direction cores, the menu agrees with the four-direction recognizer.
    @Test(arguments: [-17.0, -10, 0, 10, 17], Array(0..<4))
    func mainDirectionCoresAgreeWithFourDirectionRecognizer(offset: Double, quadrant: Int) {
        let v = vector(offset + Double(quadrant) * 90)
        let fourWay = GestureRecognizer.classify(
            dx: v.dx,
            dy: v.dy,
            previous: nil,
            unambiguousRatio: RecognizerConfiguration.default.unambiguousRatio
        )
        #expect(classify(v.dx, v.dy) == MenuDirection(fourWay))
    }

    // MARK: - Mutation-resistant edges

    @Test func verticalAndDiagonalBandEdgesAreInclusive() {
        let configuration = MenuDirectionConfiguration.default
        #expect(classify(100 * configuration.cardinalRatio, -100, previous: .upRight) == .up)
        #expect(classify(100 * configuration.diagonalRatio, -100, previous: .up) == .upRight)
    }

    @Test func nonCandidatePreviousFallsBackToTheNearerSectorIncludingDiagonals() {
        // 24.2° below the horizontal: band between right and downRight, previous upRight is no candidate.
        #expect(classify(100, 45, previous: .upRight) == .downRight)
        // 65.8° below the horizontal: band between down and downRight, previous left is no candidate.
        #expect(classify(45, 100, previous: .left) == .downRight)
    }

    @Test(arguments: [(1.0, 1.0), (1.0, -1.0), (-1.0, 1.0), (-1.0, -1.0)] as [(Double, Double)])
    func exactBoundaryTiesGoToTheMainDirectionInEveryQuadrant(signX: Double, signY: Double) {
        let horizontal: MenuDirection = signX > 0 ? .right : .left
        let vertical: MenuDirection = signY > 0 ? .down : .up
        #expect(classify(signX * 100, signY * 100 * boundaryRatio) == horizontal)
        #expect(classify(signX * 100 * boundaryRatio, signY * 100) == vertical)
    }

    /// For every tolerance the previous selection holds just inside the band and releases just outside.
    @Test(arguments: [5.0, 10.0, 22.0], Array(0..<8))
    func hysteresisFollowsTheConfiguredTolerance(tolerance: Double, index: Int) {
        let custom = MenuDirectionClassifier(configuration: MenuDirectionConfiguration(boundaryTolerance: tolerance))
        let center = Double(index) * 45
        let boundary = center + 22.5
        func direction(_ degrees: Double, previous: MenuDirection?) -> MenuDirection? {
            let v = vector(degrees)
            return custom.classify(dx: v.dx, dy: v.dy, previous: previous)
        }
        let a = direction(center, previous: nil)
        let b = direction(center + 45, previous: nil)
        #expect(a != b)
        #expect(direction(boundary - (tolerance - 0.5), previous: b) == b)
        #expect(direction(boundary + (tolerance - 0.5), previous: a) == a)
        #expect(direction(boundary - (tolerance + 0.5), previous: b) == a)
        #expect(direction(boundary + (tolerance + 0.5), previous: a) == b)
    }

    /// AK 1: the band is proportional to the four-direction band (10° of a 45° half sector).
    @Test func defaultBandIsProportionalToTheFourDirectionBand() {
        let menu = MenuDirectionConfiguration.defaultBoundaryTolerance / 22.5
        let fourWay = RecognizerConfiguration.defaultBoundaryTolerance / 45
        #expect(abs(menu - fourWay) < 1e-12)
    }

    @Test func recoversAfterTheDeadZone() {
        #expect(classify(5, -5, previous: .upRight) == nil)
        #expect(classify(100, -100, previous: nil) == .upRight)
    }

    @Test func subnormalVectorProducesNoDirection() {
        // Built from a constant instead of the literal `1e-320`: the literal underflows and
        // the Linux compiler warns about the lost precision. The value is still subnormal.
        #expect(classify(Double.leastNormalMagnitude / 2, 0) == nil)
    }

    @Test func nonFiniteOriginOrPointProducesNoDirection() {
        let good = GesturePoint(x: 0, y: 0, timestamp: 0)
        let bad = GesturePoint(x: .nan, y: 0, timestamp: 0)
        #expect(classifier.classify(from: bad, to: good, previous: nil) == nil)
        #expect(classifier.classify(from: good, to: bad, previous: .right) == nil)
        let huge = GesturePoint(x: 1e308, y: 0, timestamp: 0)
        let negativeHuge = GesturePoint(x: -1e308, y: 0, timestamp: 0)
        #expect(classifier.classify(from: negativeHuge, to: huge, previous: nil) == nil) // difference overflows
    }

    /// The two modes intentionally differ between 22.5° and 45°: four-way says right, the menu says upRight.
    @Test func menuAndFourWayDivergeOutsideTheMainCores() {
        let v = vector(35)
        let fourWay = GestureRecognizer.classify(
            dx: v.dx, dy: v.dy, previous: nil,
            unambiguousRatio: RecognizerConfiguration.default.unambiguousRatio
        )
        #expect(MenuDirection(fourWay) == .right)
        #expect(classify(v.dx, v.dy) == .upRight)
    }
}
