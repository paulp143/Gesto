import GestoCore

/// Stroke state for the HUD, reported at most once per frame (issue #167).
public enum StrokeProgress: Sendable, Equatable {
    /// Right button went down and was swallowed.
    case pressed
    /// The stroke left the click radius without a new direction. Rare: the click radius equals the
    /// segment length and the recognizer classifies a direction on the same event, so `.directions`
    /// usually wins. The HUD treats the first `.directions` like `.visible`.
    case visible
    /// Directions so far (after each new direction).
    case directions(Gesture)
}
