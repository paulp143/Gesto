import Foundation
import Testing
@testable import GestoCore

@Suite("MenuDirectionConfiguration")
struct MenuDirectionConfigurationTests {
    let tolerance = 1e-12

    @Test func defaultValues() {
        let configuration = MenuDirectionConfiguration.default
        #expect(configuration.minimumLength == 20)
        #expect(configuration.boundaryTolerance == 5)
        #expect(configuration.minimumLengthSquared == 400)
    }

    @Test func defaultEqualsPlainInit() {
        #expect(MenuDirectionConfiguration.default == MenuDirectionConfiguration())
    }

    @Test func precomputedRatiosMatchTangents() {
        let configuration = MenuDirectionConfiguration.default
        #expect(abs(configuration.cardinalRatio - 0.3152987888789835) < tolerance)
        #expect(abs(configuration.diagonalRatio - 0.5205670505517462) < tolerance)
        #expect(abs(MenuDirectionConfiguration.boundaryRatio - 0.4142135623730951) < tolerance)
    }

    @Test(arguments: [
        (-1.0, 0.0),
        (0.0, 0.0),
        (22.0, 22.0),
        (30.0, 22.0),
        (.nan, 5.0),
        (.infinity, 5.0),
        (-.infinity, 5.0),
    ] as [(Double, Double)])
    func toleranceIsClampedOrDefaulted(input: Double, expected: Double) {
        #expect(MenuDirectionConfiguration(boundaryTolerance: input).boundaryTolerance == expected)
    }

    @Test(arguments: [
        (0.0, 1.0),
        (-5.0, 1.0),
        (1.0, 1.0),
        (50.0, 50.0),
        (.nan, 20.0),
        (.infinity, 20.0),
        (-.infinity, 20.0),
    ] as [(Double, Double)])
    func minimumLengthIsClampedOrDefaulted(input: Double, expected: Double) {
        let configuration = MenuDirectionConfiguration(minimumLength: input)
        #expect(configuration.minimumLength == expected)
        #expect(configuration.minimumLengthSquared == expected * expected)
    }

    @Test func zeroToleranceCollapsesBothRatiosToTheBoundary() {
        let configuration = MenuDirectionConfiguration(boundaryTolerance: 0)
        #expect(abs(configuration.cardinalRatio - MenuDirectionConfiguration.boundaryRatio) < tolerance)
        #expect(abs(configuration.diagonalRatio - MenuDirectionConfiguration.boundaryRatio) < tolerance)
    }

    @Test func maximumToleranceKeepsDiagonalRatioBelowOne() {
        let configuration = MenuDirectionConfiguration(boundaryTolerance: MenuDirectionConfiguration.maximumBoundaryTolerance)
        #expect(configuration.diagonalRatio < 1)
        #expect(configuration.cardinalRatio > 0)
    }

    @Test func differentParametersAreNotEqual() {
        #expect(MenuDirectionConfiguration(minimumLength: 30) != MenuDirectionConfiguration())
        #expect(MenuDirectionConfiguration(boundaryTolerance: 7) != MenuDirectionConfiguration())
    }

    @Test func negativeZeroToleranceIsZero() {
        #expect(MenuDirectionConfiguration(boundaryTolerance: -0.0).boundaryTolerance == 0)
    }
}
