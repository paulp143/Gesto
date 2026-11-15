/// Result of assigning a recorded gesture to an action (issue #25, generalized in #72).
public enum GestureAssignment: Equatable, Sendable {
    /// The gesture is free (or already belongs to this action) and may be stored.
    case accepted(Gesture)
    /// Nothing usable was drawn: a plain click or an empty gesture.
    case noGesture
    /// The stroke had more directions than a gesture may have.
    case tooManyDirections
    /// `gesture` is already bound to `with`. Nothing may be overwritten.
    case conflict(gesture: Gesture, with: BoundAction)
    /// Input stopped before the stroke ended.
    case interrupted

    /// Judges `capture` for a gesture that has no action yet ("Geste hinzufügen" in an app profile,
    /// issue #73): any binding in `bindings` is a conflict.
    public static func evaluate(_ capture: GestureCapture, freeIn bindings: ActionBindings) -> GestureAssignment {
        switch capture {
        case .click:
            return .noGesture
        case .overflow:
            return .tooManyDirections
        case .interrupted:
            return .interrupted
        case .gesture(let gesture):
            guard !gesture.isEmpty else { return .noGesture }
            if let existing = bindings.action(for: gesture) {
                return .conflict(gesture: gesture, with: existing)
            }
            return .accepted(gesture)
        }
    }

    /// Judges `capture` for `action` against the effective global bindings (issue #72).
    /// A gesture bound to something other than `action` is a conflict, unless it is `current`
    /// (the gesture being re-recorded, issue #71). A gesture already bound to `action` is accepted.
    public static func evaluate(
        _ capture: GestureCapture,
        for action: BoundAction,
        replacing current: Gesture? = nil,
        globalBindings: ActionBindings
    ) -> GestureAssignment {
        switch capture {
        case .click:
            return .noGesture
        case .overflow:
            return .tooManyDirections
        case .interrupted:
            return .interrupted
        case .gesture(let gesture):
            guard !gesture.isEmpty else { return .noGesture }
            if let existing = globalBindings.action(for: gesture), existing != action, gesture != current {
                return .conflict(gesture: gesture, with: existing)
            }
            return .accepted(gesture)
        }
    }

    /// Judges `capture` for `function` against the current effective global bindings.
    ///
    /// Only an exact match is a conflict: gestures are recognized when the stroke ends, so ←↑ and
    /// ← are different keys. A disabled default (for example a switched-off ↓) still counts as
    /// taken, and so does the gesture of another system function. Re-recording the function's own
    /// gesture is accepted. Profiles are not consulted: inside a profile's app the profile wins.
    public static func evaluate(
        _ capture: GestureCapture,
        for function: SystemFunction,
        globalBindings: ActionBindings
    ) -> GestureAssignment {
        evaluate(capture, for: .system(function), globalBindings: globalBindings)
    }
}
