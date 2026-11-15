import GestoCore

/// German display names of `GestureAction` for the settings window. Exhaustive switch without
/// `default`, so every new action needs a name. Kept out of GestoCore (UI language).
enum ActionPresentation {
    static func title(for action: GestureAction) -> String {
        switch action {
        case .back: "Zurück"
        case .forward: "Vorwärts"
        case .undo: "Rückgängig"
        case .redo: "Wiederholen"
        case .closeWindow: "Fenster schließen"
        case .openSettings: "Einstellungen öffnen"
        case .openAppMenu: "App-Menü öffnen"
        case .quitApp: "App beenden"
        }
    }

    /// German display names of the system functions (issue #25).
    static func title(for function: SystemFunction) -> String {
        switch function {
        case .volumeUp: "Lautstärke erhöhen"
        case .volumeDown: "Lautstärke verringern"
        case .toggleMute: "Ton aus/ein"
        case .brightnessUp: "Helligkeit erhöhen"
        case .brightnessDown: "Helligkeit verringern"
        case .missionControl: "Mission Control"
        }
    }

    /// One hint line of the bottom HUD (issue #27): the arrows, a space, the action title,
    /// e.g. "→↓ Run in Terminal" or "↑← Rückgängig".
    static func hintText(for binding: GestureBinding) -> String {
        "\(binding.gesture.description) \(title(for: binding.action))"
    }

    /// Title of a bound action: the German name for built-ins and system functions, the
    /// profile's title for shortcuts.
    static func title(for action: BoundAction) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn)
        case .custom(let custom): custom.title
        case .system(let function): title(for: function)
        }
    }

    static let missingShortcutTitle = "Unbekanntes Kürzel"

    /// German title of a reference; a user shortcut shows its own title, an unknown id `missingShortcutTitle`.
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
        }
    }

    /// Shortcut text for the list, e.g. "⌘Z"; `nil` for system functions.
    static func shortcutText(for action: BoundAction) -> String? {
        ActionShortcut.shortcut(for: action)?.displayText
    }
}
