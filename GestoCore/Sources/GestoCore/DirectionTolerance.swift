import Foundation // `log2` and `pow`. Available on all platforms via swift-corelibs-foundation.

/// The minimum stroke segment the user chooses in the settings (issue #177), in points on macOS and in
/// pixels on Linux. It is `RecognizerConfiguration.minimumSegmentLength`, so it also decides how far the
/// pointer must move before a movement counts as a direction (and not as a click).
public enum DirectionTolerance {
    /// Smallest and largest value the user can choose.
    public static let range: ClosedRange<Int> = 5...80
    /// Today's default, equal to `RecognizerConfiguration.defaultMinimumSegmentLength`.
    public static let defaultPoints = 20

    /// The three named steps of the settings slider.
    public enum Step: CaseIterable, Sendable {
        case low, medium, high

        /// 10, 20 and 40.
        public var points: Int {
            switch self {
            case .low: 10
            case .medium: 20
            case .high: 40
            }
        }
    }

    /// Position on a logarithmic slider from 0 to 1: `log2(points / 5) / 4`, after clamping to `range`.
    /// The scale is logarithmic so that 10, 20 and 40 sit exactly at ¼, ½ and ¾, evenly spaced.
    public static func sliderPosition(forPoints points: Int) -> Double {
        log2(Double(clamped(points)) / 5) / 4
    }

    /// Inverse of `sliderPosition(forPoints:)`: `5 × 2^(4 × position)` rounded to whole points. The
    /// position is clamped to 0...1; a non-finite position gives `defaultPoints`.
    public static func points(forSliderPosition position: Double) -> Int {
        guard position.isFinite else { return defaultPoints }
        let clampedPosition = min(max(position, 0), 1)
        return clamped(Int((5 * pow(2, 4 * clampedPosition)).rounded()))
    }

    /// How close to a named step (as a fraction of the slider width) a dragged slider position is pulled onto it.
    public static let snapRadius = 0.025

    /// The named step a dragged slider position is close enough to snap to (within `snapRadius`), or `nil`.
    /// A non-finite position never snaps.
    public static func snapTarget(forSliderPosition position: Double) -> Step? {
        guard position.isFinite else { return nil }
        return Step.allCases.first { abs(sliderPosition(forPoints: $0.points) - position) <= snapRadius }
    }

    /// `position` pulled onto the exact position of a named step when it is within `snapRadius` of one, so the
    /// steps are easy to hit with a slider. Elsewhere the position is returned unchanged, so the slider stays
    /// free between the steps.
    public static func snappedPosition(_ position: Double) -> Double {
        guard let step = snapTarget(forSliderPosition: position) else { return position }
        return sliderPosition(forPoints: step.points)
    }

    /// The step with exactly these points, or `nil`.
    public static func step(forPoints points: Int) -> Step? {
        Step.allCases.first { $0.points == points }
    }

    /// `points` limited to `range`.
    public static func clamped(_ points: Int) -> Int {
        min(max(points, range.lowerBound), range.upperBound)
    }
}
