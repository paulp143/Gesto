import Foundation // `tan` only. Available on all platforms via swift-corelibs-foundation.

/// Tunable parameters of `GestureRecognizer`.
///
/// Directions use four fixed 90° sectors centered on the axes. Around each 45° sector boundary
/// lies an ambiguity band of ±`boundaryTolerance` degrees. Inside that band the previous direction
/// is kept if it is one of the two candidates, otherwise the dominant component decides.
public struct RecognizerConfiguration: Sendable, Equatable {
    /// Default minimum movement in points before a segment produces a direction.
    public static let defaultMinimumSegmentLength: Double = 20
    /// Default half-width of the ambiguity band around each 45° boundary, in degrees.
    public static let defaultBoundaryTolerance: Double = 10
    /// Largest accepted tolerance. 45° would make every movement ambiguous.
    public static let maximumBoundaryTolerance: Double = 44
    /// Default upper limit of directions per stroke.
    public static let defaultMaximumDirections: Int = 8

    public static let `default` = RecognizerConfiguration()

    /// Minimum distance (points) between the segment anchor and the current point. Movements
    /// shorter than this never produce a direction, which filters jitter. Clamped to `>= 1`.
    public let minimumSegmentLength: Double
    /// Half-width (degrees) of the ambiguity band around each 45° boundary. Clamped to `0...44`.
    public let boundaryTolerance: Double
    /// Upper limit of directions per stroke. A stroke with more directions is discarded and
    /// `finish()` returns `Gesture.empty`. This keeps memory bounded (e.g. after a missed
    /// mouse-up) and prevents scribbles from triggering actions. Clamped to `>= 1`.
    public let maximumDirections: Int

    /// `minimumSegmentLength²`, so the hot path avoids `sqrt`.
    let minimumSegmentLengthSquared: Double
    /// `tan(45° − boundaryTolerance)`. A vector is unambiguously horizontal when
    /// `|dy| <= |dx| * unambiguousRatio` (vertical analogously).
    let unambiguousRatio: Double

    public init(
        minimumSegmentLength: Double = RecognizerConfiguration.defaultMinimumSegmentLength,
        boundaryTolerance: Double = RecognizerConfiguration.defaultBoundaryTolerance,
        maximumDirections: Int = RecognizerConfiguration.defaultMaximumDirections
    ) {
        let length = minimumSegmentLength.isFinite
            ? Swift.max(1, minimumSegmentLength)
            : RecognizerConfiguration.defaultMinimumSegmentLength
        let tolerance = boundaryTolerance.isFinite
            ? Swift.min(Swift.max(0, boundaryTolerance), RecognizerConfiguration.maximumBoundaryTolerance)
            : RecognizerConfiguration.defaultBoundaryTolerance
        self.minimumSegmentLength = length
        self.boundaryTolerance = tolerance
        self.maximumDirections = Swift.max(1, maximumDirections)
        self.minimumSegmentLengthSquared = length * length
        self.unambiguousRatio = tan((45 - tolerance) * Double.pi / 180)
    }
}
