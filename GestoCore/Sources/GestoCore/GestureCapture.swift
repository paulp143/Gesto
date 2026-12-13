/// What a gesture recording captured, in the settings (issue #25).
public enum GestureCapture: Equatable, Sendable {
    /// A recognized, non-empty gesture.
    case gesture(Gesture)
    /// The stroke never left the click radius.
    case click
    /// The stroke had more directions than `RecognizerConfiguration.maximumDirections`.
    case overflow
    /// Input stopped before a stroke ended (pause, permission loss).
    case interrupted

    /// The capture a pointer event produced, or `nil` if the event does not end a stroke.
    ///
    /// `outcome` is what `StrokeTracker.handleWithFeedback(_:)` returned for `event`'s `phase`:
    /// a delivered gesture is `.gesture`, a replayed click is `.click`, and a swallowed `up` that
    /// reports a discarded stroke is `.overflow`. Everything else (drags, downs, pass-through)
    /// is `nil`. O(1), no allocation beyond the gesture itself.
    public init?(stroke outcome: StrokeOutcome, phase: PointerEvent.Phase) {
        self.init(stroke: outcome, endsStroke: phase == .up)
    }

    /// Same as `init?(stroke:phase:)`, for platforms that report a stroke end without a pointer phase
    /// (key triggers, issue #281): `endsStroke` is `true` for the event that ended the stroke.
    public init?(stroke outcome: StrokeOutcome, endsStroke: Bool) {
        switch outcome.decision {
        case .deliver(let gesture):
            guard !gesture.isEmpty else { return nil }
            self = .gesture(gesture)
        case .replayClick:
            self = .click
        case .suppress:
            guard endsStroke, outcome.feedback == .end(.discarded) else { return nil }
            self = .overflow
        case .passThrough:
            return nil
        }
    }
}
