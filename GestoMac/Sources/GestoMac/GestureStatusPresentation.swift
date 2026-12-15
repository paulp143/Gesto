import GestoCore

/// Status text (German and English, see `Localization`) and SF Symbol per `GestureInputStatus`, shared by menu icon and menu.
enum GestureStatusPresentation {
    static func text(for status: GestureInputStatus) -> String {
        switch status {
        case .inactive: Localization.text(de: "Gesten inaktiv", en: "Gestures inactive")
        case .paused: Localization.text(de: "Gesten pausiert", en: "Gestures paused")
        case .permissionMissing: Localization.text(de: "Berechtigung fehlt", en: "Permission missing")
        case .running: Localization.text(de: "Gesten aktiv", en: "Gestures active")
        case .unavailable: Localization.text(de: "Gesten nicht verfügbar", en: "Gestures unavailable")
        }
    }

    static func symbolName(for status: GestureInputStatus) -> String {
        switch status {
        case .running: "hand.draw"
        case .paused: "pause.circle"
        case .inactive, .permissionMissing, .unavailable: "hand.raised.slash"
        }
    }

    /// Lines of the status menu (the entries that need no model).
    static var permissionIntro: String {
        Localization.text(
            de: "Gesto braucht Zugriff auf die Bedienungshilfen:",
            en: "Gesto needs access to Accessibility:"
        )
    }
    static var permissionPath: String {
        Localization.text(
            de: "Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen",
            en: "System Settings → Privacy & Security → Accessibility"
        )
    }
    static var openAccessibilityTitle: String {
        Localization.text(de: "Bedienungshilfen öffnen …", en: "Open Accessibility Settings …")
    }
    static var settingsTitle: String { Localization.text(de: "Einstellungen …", en: "Settings …") }
    static var quitTitle: String { Localization.text(de: "Beenden", en: "Quit Gesto") }
}
