import GestoCore

/// Texts of the Linux tray icon (issue #265), handed to the C shim once at agent start. The shim holds no UI text.
public enum TrayTexts {
    public static var settings: String { Localization.text(de: "Einstellungen…", en: "Settings…") }
    public static var pauseGestures: String { Localization.text(de: "Gesten pausieren", en: "Pause Gestures") }
    public static var resumeGestures: String { Localization.text(de: "Gesten fortsetzen", en: "Resume Gestures") }
    public static var quit: String { Localization.text(de: "Gesto beenden", en: "Quit Gesto") }
    public static var tooltipActive: String { Localization.text(de: "Gesten aktiv", en: "Gestures active") }
    public static var tooltipPaused: String { Localization.text(de: "Gesten pausiert", en: "Gestures paused") }
}
