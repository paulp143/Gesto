import Foundation // `tan` only. Available on all platforms via swift-corelibs-foundation.

/// Tunable parameters of `MenuDirectionClassifier`.
///
/// Eight 45° sectors are centered on the axes and diagonals. Around each 22.5° sector boundary
/// lies an ambiguity band of ±`boundaryTolerance` degrees. Inside that band the previous
/// direction is kept if it is one of the two candidates, otherwise the nearer sector wins.
public struct MenuDirectionConfiguration: Sendable, Equatable {
    /// Default minimum vector length in points before a direction is produced.
    public static let defaultMinimumLength: Double = 20
    /// Default half-width of the ambiguity band around each 22.5° boundary, in degrees.
    /// Proportional to the 10° used for four 90° sectors (band / half sector = 22 %).
    public static let defaultBoundaryTolerance: Double = 5
    /// Largest accepted tolerance. 22.5° would shrink the main-direction core to the axis itself.
    public static let maximumBoundaryTolerance: Double = 22

    public static let `default` = MenuDirectionConfiguration()

    /// Minimum distance (points) from the origin. Shorter vectors produce no direction.
    /// Clamped to `>= 1`.
    public let minimumLength: Double
    /// Half-width (degrees) of the ambiguity band around each 22.5° boundary. Clamped to `0...22`.
    public let boundaryTolerance: Double

    /// `minimumLength²`, so the hot path avoids `sqrt`.
    let minimumLengthSquared: Double
    /// `tan(22.5° − boundaryTolerance)`. The minor component is at most `major * cardinalRatio`
    /// for an unambiguous main direction.
    let cardinalRatio: Double
    /// `tan(22.5° + boundaryTolerance)`. The minor component is at least `major * diagonalRatio`
    /// (in both directions) for an unambiguous diagonal.
    let diagonalRatio: Double
    /// `tan(22.5°) = √2 − 1`. The exact sector boundary, used to decide inside the band.
    static let boundaryRatio: Double = 2.0.squareRoot() - 1

    public init(
        minimumLength: Double = MenuDirectionConfiguration.defaultMinimumLength,
        boundaryTolerance: Double = MenuDirectionConfiguration.defaultBoundaryTolerance
    ) {
        let length = minimumLength.isFinite
            ? Swift.max(1, minimumLength)
            : MenuDirectionConfiguration.defaultMinimumLength
        let tolerance = boundaryTolerance.isFinite
            ? Swift.min(Swift.max(0, boundaryTolerance), MenuDirectionConfiguration.maximumBoundaryTolerance)
            : MenuDirectionConfiguration.defaultBoundaryTolerance
        self.minimumLength = length
        self.boundaryTolerance = tolerance
        self.minimumLengthSquared = length * length
        self.cardinalRatio = tan((22.5 - tolerance) * Double.pi / 180)
        self.diagonalRatio = tan((22.5 + tolerance) * Double.pi / 180)
    }
}
