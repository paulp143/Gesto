extension ActionBindings {
    /// The global bindings: every default of `defaults` as `.builtIn`, plus each system
    /// function's gesture as `.system` (issue #25).
    ///
    /// A system gesture never replaces a default: if a default already uses the gesture (for
    /// example because a later version added it), the system entry is dropped. If two system
    /// functions share a gesture, the first in `SystemFunction.allCases` order wins. Empty gestures
    /// are dropped. This keeps the result well defined even for hand-edited stored settings.
    public static func global(defaults: ActionMap, systemFunctions: [SystemFunction: Gesture]) -> ActionBindings {
        var actions = ActionBindings(defaults).actions
        for function in SystemFunction.allCases {
            guard let gesture = systemFunctions[function], !gesture.isEmpty, actions[gesture] == nil else { continue }
            actions[gesture] = .system(function)
        }
        return ActionBindings(actions)
    }
}

/// Result of assigning a recorded gesture to a system function (issue #25).
public enum GestureAssignment: Equatable, Sendable {
    /// The gesture is free (or already belongs to this function) and may be stored.
    case accepted(Gesture)
    /// Nothing usable was drawn: a plain click or an empty gesture.
    case noGesture
    /// The stroke had more directions than a gesture may have.
    case tooManyDirections
    /// `gesture` is already bound to `with`. Nothing may be overwritten.
    case conflict(gesture: Gesture, with: BoundAction)
    /// Input stopped before the stroke ended.
    case interrupted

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
        switch capture {
        case .click:
            return .noGesture
        case .overflow:
            return .tooManyDirections
        case .interrupted:
            return .interrupted
        case .gesture(let gesture):
            guard !gesture.isEmpty else { return .noGesture }
            if let existing = globalBindings.action(for: gesture), existing != .system(function) {
                return .conflict(gesture: gesture, with: existing)
            }
            return .accepted(gesture)
        }
    }
}
