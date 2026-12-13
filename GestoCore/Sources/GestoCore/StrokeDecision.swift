/// What the platform layer must do with the event it just passed to `StrokeTracker`.
public enum StrokeDecision: Sendable, Equatable {
    /// Forward the event unchanged.
    case passThrough
    /// Drop the event.
    case suppress
    /// Drop the event. A non-empty gesture was recognized and must be handed to the handler.
    /// For a modifier trigger the platform still forwards the modifier event (issue #281).
    case deliver(Gesture)
    /// Drop the event. The stroke was a plain click: post a synthetic, marked down + up of the
    /// trigger button at `point` (the original down location) so context menus keep working.
    /// For a key trigger it means: replay the trigger key. For a modifier trigger nothing is replayed (issue #281).
    case replayClick(at: GesturePoint)
}
