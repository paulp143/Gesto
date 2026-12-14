import GestoCore

/// Display names for the settings window. The names shared with Linux come from `ActionTitles` (GestoCore), in
/// German and English (issue #263); the texts only the Mac shows are pairs of `Localization.text`.
enum ActionPresentation {
    static func title(for action: GestureAction) -> String {
        ActionTitles.title(for: action)
    }

    /// Shown in the bottom HUD when a stroke ends a pending quit confirmation (issue #77).
    static var quitCancelledTitle: String {
        Localization.text(de: "Beenden abgebrochen", en: "Quit cancelled")
    }

    /// Persistent HUD hint while a quit waits for confirmation (issue #77).
    static func quitConfirmationPrompt(_ gesture: Gesture) -> String {
        Localization.text(
            de: "Zum Beenden bestätigen: \(gesture.description)",
            en: "Confirm to quit: \(gesture.description)"
        )
    }

    /// Name shown in the bottom HUD for a previewed resolution; `nil` if unbound.
    static func feedbackLabel(for resolution: ActionResolution) -> String? {
        switch resolution {
        case .unbound:
            nil
        case .enabled(let action):
            title(for: action)
        case .disabled(let action):
            ActionTitles.disabledTitle(title(for: action))
        case .awaitingConfirmation:
            title(for: GestureAction.quitApp)
        case .confirmationCancelled:
            quitCancelledTitle
        }
    }

    /// Display names of the system functions (issue #25).
    static func title(for function: SystemFunction) -> String {
        ActionTitles.title(for: function)
    }

    /// One hint line of the bottom HUD (issue #27): the arrows, a space, the action title,
    /// e.g. "→↓ Run in Terminal" or "↑← Rückgängig".
    static func hintText(for binding: GestureBinding) -> String {
        "\(binding.gesture.description) \(title(for: binding.action))"
    }

    static func activateAppTitle(_ app: LauncherApp) -> String {
        ActionTitles.activateAppTitle(app)
    }

    static func appUnavailableHint(_ app: LauncherApp) -> String {
        Localization.text(de: "App nicht verfügbar: \(app.name)", en: "App not available: \(app.name)")
    }

    /// Title of a bound action: the name for built-ins and system functions, the profile's title for shortcuts.
    static func title(for action: BoundAction) -> String {
        ActionTitles.title(for: action)
    }

    static var missingShortcutTitle: String {
        Localization.text(de: "Unbekanntes Kürzel", en: "Unknown Shortcut")
    }

    /// Title of a reference; a user shortcut shows its own title, an unknown id `missingShortcutTitle`.
    static func title(for reference: ActionReference, userShortcuts: [UserShortcut]) -> String {
        switch reference {
        case .builtIn(let action):
            return title(for: action)
        case .system(let function):
            return title(for: function)
        case .userShortcut(let id):
            return userShortcuts.first(where: { $0.id == id })?.title ?? missingShortcutTitle
        case .profileShortcut(let title):
            return title
        case .activateApp(let app):
            return activateAppTitle(app)
        }
    }

    /// Shortcut text for the list, e.g. "⌘Z"; `nil` for system functions.
    static func shortcutText(for action: BoundAction) -> String? {
        ActionShortcut.shortcut(for: action)?.displayText
    }
}
