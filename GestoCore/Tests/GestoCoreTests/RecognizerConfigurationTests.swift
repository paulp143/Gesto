import Foundation
import Testing
@testable import GestoCore

@Suite("RecognizerConfiguration")
struct RecognizerConfigurationTests {
    @Test func defaults() {
        let configuration = RecognizerConfiguration.default
        #expect(configuration.minimumSegmentLength == 20)
        #expect(configuration.boundaryTolerance == 10)
        #expect(abs(configuration.unambiguousRatio - tan(35 * Double.pi / 180)) < 1e-12)
        #expect(configuration.minimumSegmentLengthSquared == 400)
    }

    @Test func customValuesAreKept() {
        let configuration = RecognizerConfiguration(minimumSegmentLength: 50, boundaryTolerance: 5)
        #expect(configuration.minimumSegmentLength == 50)
        #expect(configuration.boundaryTolerance == 5)
        #expect(configuration.minimumSegmentLengthSquared == 2500)
    }

    @Test func lengthIsClampedToOne() {
        #expect(RecognizerConfiguration(minimumSegmentLength: 0).minimumSegmentLength == 1)
        #expect(RecognizerConfiguration(minimumSegmentLength: -10).minimumSegmentLength == 1)
    }

    @Test func nonFiniteLengthFallsBackToDefault() {
        #expect(RecognizerConfiguration(minimumSegmentLength: .nan).minimumSegmentLength == 20)
        #expect(RecognizerConfiguration(minimumSegmentLength: .infinity).minimumSegmentLength == 20)
    }

    @Test func toleranceIsClamped() {
        #expect(RecognizerConfiguration(boundaryTolerance: -5).boundaryTolerance == 0)
        #expect(RecognizerConfiguration(boundaryTolerance: 60).boundaryTolerance == 44)
    }

    @Test func nonFiniteToleranceFallsBackToDefault() {
        #expect(RecognizerConfiguration(boundaryTolerance: .nan).boundaryTolerance == 10)
    }

    @Test func zeroToleranceGivesRatioOfOne() {
        #expect(abs(RecognizerConfiguration(boundaryTolerance: 0).unambiguousRatio - 1) < 1e-12)
    }

    @Test func maximumDirectionsDefaultAndCustom() {
        #expect(RecognizerConfiguration.default.maximumDirections == 8)
        #expect(RecognizerConfiguration(maximumDirections: 3).maximumDirections == 3)
    }

    @Test func maximumDirectionsIsClampedToOne() {
        #expect(RecognizerConfiguration(maximumDirections: 0).maximumDirections == 1)
        #expect(RecognizerConfiguration(maximumDirections: -3).maximumDirections == 1)
    }

    @Test func defaultEqualsDefaultInit() {
        #expect(RecognizerConfiguration.default == RecognizerConfiguration())
    }
}
