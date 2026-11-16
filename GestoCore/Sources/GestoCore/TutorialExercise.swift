/// One practice task of a tutorial step (issue #100).
public enum TutorialExercise: Hashable, Sendable {
    /// Any non-empty gesture ("Rechtsklick ziehen").
    case anyGesture
    /// Exactly the single-direction gesture of `direction`.
    case direction(Direction)
    /// Exactly `gesture`, the user's effective global gesture for `action`.
    case action(GestureAction, Gesture)

    /// The gesture the user must draw; `nil` for `.anyGesture`.
    public var expectedGesture: Gesture? {
        switch self {
        case .anyGesture: nil
        case .direction(let direction): Gesture(direction)
        case .action(_, let gesture): gesture
        }
    }

    /// `true` if `gesture` solves the exercise. An empty gesture never does. O(directions).
    public func accepts(_ gesture: Gesture) -> Bool {
        guard !gesture.isEmpty else { return false }
        guard let expected = expectedGesture else { return true }
        return gesture == expected
    }

    /// The Grundgesten exercises in order: any gesture, → ← ↑ ↓, then back and undo.
    /// A `nil` gesture leaves its exercise out.
    public static func basicGestures(back: Gesture?, undo: Gesture?) -> [TutorialExercise] {
        var exercises: [TutorialExercise] = [
            .anyGesture,
            .direction(.right),
            .direction(.left),
            .direction(.up),
            .direction(.down),
        ]
        if let back { exercises.append(.action(.back, back)) }
        if let undo { exercises.append(.action(.undo, undo)) }
        return exercises
    }
}

extension GestoSettings {
    /// Grundgesten for the user's effective global bindings. Back and undo use the first global
    /// gesture of the action in hint order; an action without a global gesture or switched off
    /// is left out. Called once per tutorial start, never per event.
    public func tutorialBasicExercises(defaults: ActionMap) -> [TutorialExercise] {
        TutorialExercise.basicGestures(
            back: firstTutorialGesture(for: .back, defaults: defaults),
            undo: firstTutorialGesture(for: .undo, defaults: defaults)
        )
    }

    private func firstTutorialGesture(for action: GestureAction, defaults: ActionMap) -> Gesture? {
        guard isActionEnabled(action) else { return nil }
        return globalGestures(for: .builtIn(action), defaults: defaults).first
    }
}
