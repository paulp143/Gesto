import GestoCore

/// Display names for the HUD, the help bar and the settings window (issue #172). The names come from `ActionTitles`
/// (GestoCore), the same as on the Mac, in German and English (issue #263), so both platforms name actions alike.
public enum LinuxActionPresentation {
    public static func title(for action: GestureAction) -> String {
        ActionTitles.title(for: action)
    }

    public static func title(for function: SystemFunction) -> String {
        ActionTitles.title(for: function)
    }

    /// Built-ins and system functions by their name, shortcuts by their profile title.
    public static func title(for action: BoundAction) -> String {
        ActionTitles.title(for: action)
    }

    /// The HUD line for a previewed resolution. `nil` shows no action name: an unbound gesture, and the
    /// quit confirmation states, which cannot occur on Linux (there is no quit action).
    public static func feedbackLabel(for resolution: ActionResolution) -> String? {
        switch resolution {
        case .unbound, .awaitingConfirmation, .confirmationCancelled: nil
        case .enabled(let action): title(for: action)
        case .disabled(let action): ActionTitles.disabledTitle(title(for: action))
        }
    }

    public static func arrows(_ gesture: Gesture) -> String {
        gesture.description
    }

    /// "Gesten" / "Gestures" for no app or an app without a profile, else "Gesten · <identifier>" / "Gestures · <identifier>".
    public static func helpBarTitle(appIdentifier: String?, hasProfile: Bool) -> String {
        guard let appIdentifier, hasProfile else { return Localization.text(de: Localization.text(de: "Gesten", en: "Gestures"), en: "Gestures") }
        return Localization.text(de: "Gesten · \(appIdentifier)", en: "Gestures · \(appIdentifier)")
    }
}
