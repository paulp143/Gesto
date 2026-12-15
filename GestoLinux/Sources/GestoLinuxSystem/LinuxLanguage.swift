import Foundation
import GestoCore
import GestoLinuxKit

/// The UI language on Linux (issue #265): the preference in settings.json, and for "system" LANGUAGE, LC_ALL,
/// LC_MESSAGES and LANG (gettext order). English for an unset, C or POSIX locale and for any other language.
public enum LinuxLanguage {
    /// Pure: `settingsData` is the content of `<config>/settings.json` or nil.
    public static func resolve(environment: [String: String], settingsData: Data?) -> Language {
        LanguagePreference.stored(inSettingsData: settingsData).resolve { Language.resolve(environment: environment) }
    }

    /// `<config>/settings.json` (the file `LinuxSettingsFile` writes), or nil without a config directory.
    public static func settingsFile(environment: [String: String]) -> String? {
        LinuxPaths.configDirectory(environment: environment).map { $0 + "/settings.json" }
    }

    /// Called first by each process: reads settings.json once (nil if missing or unreadable) and configures.
    /// Not unit-tested: it sets the process-wide language, and tests run in parallel; `resolve` carries the logic.
    public static func configure(environment: [String: String]) {
        let data = settingsFile(environment: environment).flatMap { FileManager.default.contents(atPath: $0) }
        Localization.configure(resolve(environment: environment, settingsData: data))
    }
}
