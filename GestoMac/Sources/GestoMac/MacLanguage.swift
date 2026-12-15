import Foundation
import GestoCore

/// The UI language on macOS (issue #264). With the stored preference `system` it is the bundle's best match among
/// its localizations (de, en), which also honors the per-app language in System Settings; any other language gives
/// English. Read once at start, before the first text is shown.
@MainActor
enum MacLanguage {
    static func system(preferredLocalizations: [String] = Bundle.main.preferredLocalizations) -> Language {
        Language.resolve(preferredLanguages: preferredLocalizations)
    }

    /// The preference stored in the settings, read once at start (the UserDefaults key of `UserDefaultsSettingsStorage`).
    static func storedPreference(defaults: UserDefaults = .standard) -> LanguagePreference {
        LanguagePreference.stored(inSettingsData: defaults.data(forKey: UserDefaultsSettingsStorage.key))
    }

    /// The language of this run: the stored preference, with `.system` resolved through the bundle.
    static func launchLanguage(
        defaults: UserDefaults = .standard,
        preferredLocalizations: [String] = Bundle.main.preferredLocalizations
    ) -> Language {
        storedPreference(defaults: defaults).resolve { system(preferredLocalizations: preferredLocalizations) }
    }
}
