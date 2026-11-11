/// What the platform layer must do with the event it just passed to `StrokeTracker`.
public enum StrokeDecision: Sendable, Equatable {
    /// Forward the event unchanged.
    case passThrough
    /// Drop the event.
    case suppress
    /// Drop the event. A non-empty gesture was recognized and must be handed to the handler.
    case deliver(Gesture)
    /// Drop the event. The stroke was a plain click: post a synthetic, marked down + up of the
    /// trigger button at `point` (the original down location) so context menus keep working.
    case replayClick(at: GesturePoint)
}
