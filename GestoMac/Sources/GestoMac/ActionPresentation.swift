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
        }
    }

    /// Title of a bound action: the German name for built-ins, the profile's title for shortcuts.
    static func title(for action: BoundAction) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn)
        case .custom(let custom): custom.title
        }
    }
}
