/// The steps of the onboarding tutorial (issue #97), in order.
public enum TutorialStep: Int, CaseIterable, Sendable, Equatable {
    /// Grundgesten (issue #100): practice exercises on the practice area.
    case basicGestures
    /// App-Menü (issue #101). A text page until that issue replaces it.
    case appMenu
    /// Einstellungen (issue #102). A text page until that issue replaces it.
    case settings
}

/// How the tutorial ended. Both end states set the one-time flag (issue #98).
public enum TutorialEnd: Sendable, Equatable {
    case completed
    case skipped
}
