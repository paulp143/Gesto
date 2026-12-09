import GestoCore

/// German display names for the HUD, the help bar and (later) the settings window (issue #172). The
/// wording is the same as `ActionPresentation` of the Mac app, so both platforms name actions alike.
/// Exhaustive switches without `default`: a new action needs a name here.
public enum LinuxActionPresentation {
    public static func title(for action: GestureAction) -> String {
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

    public static func title(for function: SystemFunction) -> String {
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

    /// Built-ins and system functions by their German name, shortcuts by their profile title.
    public static func title(for action: BoundAction) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn)
        case .custom(let custom): custom.title
        case .system(let function): title(for: function)
        case .activateApp(let app): "App aktivieren: \(app.name)"
        }
    }

    /// The HUD line for a previewed resolution. `nil` shows no action name: an unbound gesture, and the
    /// quit confirmation states, which cannot occur on Linux (there is no quit action).
    public static func feedbackLabel(for resolution: ActionResolution) -> String? {
        switch resolution {
        case .unbound, .awaitingConfirmation, .confirmationCancelled: nil
        case .enabled(let action): title(for: action)
        case .disabled(let action): "\(title(for: action)) (aus)"
        }
    }

    public static func arrows(_ gesture: Gesture) -> String {
        gesture.description
    }

    /// "Gesten" for no app or an app without a profile, else "Gesten · <identifier>".
    public static func helpBarTitle(appIdentifier: String?, hasProfile: Bool) -> String {
        guard let appIdentifier, hasProfile else { return "Gesten" }
        return "Gesten · \(appIdentifier)"
    }
}
