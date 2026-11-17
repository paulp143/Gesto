/// The steps of the onboarding tutorial (issue #97), in order.
public enum TutorialStep: Int, CaseIterable, Sendable, Equatable {
    /// Grundgesten (issue #100): practice exercises on the practice area.
    case basicGestures
    /// App menu (issue #101): pick the apps of the app menu in a 3×3 grid. No exercises.
    case appMenu
    /// Settings (issue #102): a short tour of the settings tabs. No exercises.
    case settings
}

/// How the tutorial ended. Both end states set the one-time flag (issue #98).
public enum TutorialEnd: Sendable, Equatable {
    case completed
    case skipped
}
