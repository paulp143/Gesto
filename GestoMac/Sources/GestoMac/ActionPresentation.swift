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
        case .closeTab: "Tab schließen"
        case .reopenTab: "Tab wieder öffnen"
        case .closeWindow: "Fenster schließen"
        case .hideApp: "App ausblenden"
        case .openSettings: "Einstellungen öffnen"
        case .openAppMenu: "App-Menü öffnen"
        case .searchMenu: "Such-Menü öffnen"
        case .quitApp: "App beenden"
        case .newWindow: "Neues Fenster"
        case .save: "Speichern"
        case .saveAs: "Speichern unter"
        case .newFolder: "Neuer Ordner"
        case .rename: "Umbenennen"
        case .selectAll: "Alles auswählen"
        case .copy: "Kopieren"
        case .paste: "Einfügen"
        case .cut: "Ausschneiden"
        case .italic: "Kursiv"
        case .toggleSidebar: "Seitenleiste ein/aus"
        case .openHelp: "Hilfe-Fenster"
        case .spotlight: "Spotlight"
        case .find: "Suche in der App"
        case .switchApp: "App wechseln"
        case .screenshot: "Screenshot"
        case .openGestoSettings: "Gesto-Einstellungen öffnen"
        }
    }

    /// Shown in the bottom HUD when a stroke ends a pending quit confirmation (issue #77).
    static let quitCancelledTitle = "Beenden abgebrochen"

    /// Persistent HUD hint while a quit waits for confirmation (issue #77).
    static func quitConfirmationPrompt(_ gesture: Gesture) -> String {
        "Zum Beenden bestätigen: \(gesture.description)"
    }

    /// Name shown in the bottom HUD for a previewed resolution; `nil` if unbound.
    static func feedbackLabel(for resolution: ActionResolution) -> String? {
        switch resolution {
        case .unbound:
            nil
        case .enabled(let action):
            title(for: action)
        case .disabled(let action):
            "\(title(for: action)) (aus)"
        case .awaitingConfirmation:
            title(for: GestureAction.quitApp)
        case .confirmationCancelled:
            quitCancelledTitle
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
        case .playPause: "Play/Pause"
        }
    }

    /// One hint line of the bottom HUD (issue #27): the arrows, a space, the action title,
    /// e.g. "→↓ Run in Terminal" or "↑← Rückgängig".
    static func hintText(for binding: GestureBinding) -> String {
        "\(binding.gesture.description) \(title(for: binding.action))"
    }

    static func activateAppTitle(_ app: LauncherApp) -> String { "App aktivieren: \(app.name)" }
    static func appUnavailableHint(_ app: LauncherApp) -> String { "App nicht verfügbar: \(app.name)" }

    /// Title of a bound action: the German name for built-ins and system functions, the
    /// profile's title for shortcuts.
    static func title(for action: BoundAction) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn)
        case .custom(let custom): custom.title
        case .system(let function): title(for: function)
        case .activateApp(let app): activateAppTitle(app)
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
        case .activateApp(let app):
            return activateAppTitle(app)
        }
    }

    /// Shortcut text for the list, e.g. "⌘Z"; `nil` for system functions.
    static func shortcutText(for action: BoundAction) -> String? {
        ActionShortcut.shortcut(for: action)?.displayText
    }
}
