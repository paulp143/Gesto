/// Texts of the language section in the General tab, shared by macOS and Linux (issue #262).
public enum LanguageSettingsTexts {
    public static var sectionTitle: String {
        Localization.text(de: "Sprache", en: "Language")
    }

    /// Name of an option. The language names are always in their own language, so they can be found in the
    /// wrong language too.
    public static func optionTitle(_ preference: LanguagePreference) -> String {
        switch preference {
        case .system: Localization.text(de: "Systemsprache", en: "System Language")
        case .german: "Deutsch"
        case .english: "English"
        }
    }

    public static var restartHint: String {
        Localization.text(de: "Wird nach dem Neustart von Gesto übernommen.", en: "Takes effect after Gesto restarts.")
    }

    public static var restartButton: String {
        Localization.text(de: "Jetzt neu starten", en: "Restart Now")
    }

    public static var restartFailed: String {
        Localization.text(
            de: "Gesto konnte nicht neu gestartet werden. Bitte beenden und wieder öffnen.",
            en: "Gesto could not restart. Please quit and open it again."
        )
    }
}
