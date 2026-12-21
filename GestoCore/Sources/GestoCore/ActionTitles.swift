/// Display names of actions in German and English (issues #262, #263), shared by macOS and Linux.
/// Exhaustive switches without `default`: a new action needs both names.
public enum ActionTitles {
    public static func title(for action: GestureAction, in language: Language = Localization.language) -> String {
        switch action {
        case .back: text(de: "Zurück", en: "Back", in: language)
        case .forward: text(de: "Vorwärts", en: "Forward", in: language)
        case .undo: text(de: "Rückgängig", en: "Undo", in: language)
        case .redo: text(de: "Wiederholen", en: "Redo", in: language)
        case .closeTab: text(de: "Tab schließen", en: "Close Tab", in: language)
        case .reopenTab: text(de: "Tab wieder öffnen", en: "Reopen Tab", in: language)
        case .closeWindow: text(de: "Fenster schließen", en: "Close Window", in: language)
        case .hideApp: text(de: "App ausblenden", en: "Hide App", in: language)
        case .openSettings: text(de: "Einstellungen öffnen", en: "Open Settings", in: language)
        case .openAppMenu: text(de: "App-Menü öffnen", en: "Open App Menu", in: language)
        case .searchMenu: text(de: "Such-Menü öffnen", en: "Open Search Menu", in: language)
        case .appFunctionMenu: text(de: "App-Funktionsmenü öffnen", en: "Open App Function Menu", in: language)
        case .quitApp: text(de: "App beenden", en: "Quit App", in: language)
        case .newWindow: text(de: "Neues Fenster", en: "New Window", in: language)
        case .save: text(de: "Speichern", en: "Save", in: language)
        case .saveAs: text(de: "Speichern unter", en: "Save As", in: language)
        case .newFolder: text(de: "Neuer Ordner", en: "New Folder", in: language)
        case .rename: text(de: "Umbenennen", en: "Rename", in: language)
        case .selectAll: text(de: "Alles auswählen", en: "Select All", in: language)
        case .copy: text(de: "Kopieren", en: "Copy", in: language)
        case .paste: text(de: "Einfügen", en: "Paste", in: language)
        case .cut: text(de: "Ausschneiden", en: "Cut", in: language)
        case .italic: text(de: "Kursiv", en: "Italic", in: language)
        case .toggleSidebar: text(de: "Seitenleiste ein/aus", en: "Toggle Sidebar", in: language)
        case .openHelp: text(de: "Hilfe-Fenster", en: "Help Window", in: language)
        case .spotlight: text(de: "Spotlight", en: "Spotlight", in: language)
        case .find: text(de: "Suche in der App", en: "Find in App", in: language)
        case .switchApp: text(de: "App wechseln", en: "Switch App", in: language)
        case .screenshot: text(de: "Screenshot", en: "Screenshot", in: language)
        case .openGestoSettings: text(de: "Gesto-Einstellungen öffnen", en: "Open Gesto Settings", in: language)
        }
    }

    public static func title(for function: SystemFunction, in language: Language = Localization.language) -> String {
        switch function {
        case .volumeUp: text(de: "Lautstärke erhöhen", en: "Volume Up", in: language)
        case .volumeDown: text(de: "Lautstärke verringern", en: "Volume Down", in: language)
        case .toggleMute: text(de: "Ton aus/ein", en: "Mute On/Off", in: language)
        case .brightnessUp: text(de: "Helligkeit erhöhen", en: "Brightness Up", in: language)
        case .brightnessDown: text(de: "Helligkeit verringern", en: "Brightness Down", in: language)
        case .missionControl: text(de: "Mission Control", en: "Mission Control", in: language)
        case .playPause: text(de: "Play/Pause", en: "Play/Pause", in: language)
        }
    }

    /// "App aktivieren: Safari" / "Activate App: Safari".
    public static func activateAppTitle(_ app: LauncherApp, in language: Language = Localization.language) -> String {
        text(de: "App aktivieren: \(app.name)", en: "Activate App: \(app.name)", in: language)
    }

    /// Built-ins and system functions by name, custom shortcuts by their own title, apps via `activateAppTitle`.
    public static func title(for action: BoundAction, in language: Language = Localization.language) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn, in: language)
        case .custom(let custom): custom.title
        case .system(let function): title(for: function, in: language)
        case .activateApp(let app): activateAppTitle(app, in: language)
        }
    }

    /// "Kopieren (aus)" / "Copy (off)".
    public static func disabledTitle(_ title: String, in language: Language = Localization.language) -> String {
        text(de: "\(title) (aus)", en: "\(title) (off)", in: language)
    }

    private static func text(de german: String, en english: String, in language: Language) -> String {
        Localization.text(de: german, en: english, in: language)
    }
}
