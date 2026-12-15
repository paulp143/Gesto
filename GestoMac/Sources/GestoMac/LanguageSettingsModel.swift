import GestoCore
import Observation

/// The language section of the General tab (issue #262). The choice is stored at once, through the settings model,
/// and takes effect after a restart: the language is fixed at process start, so nothing has to observe it at run time.
@MainActor
@Observable
final class LanguageSettingsModel {
    static let options: [LanguagePreference] = [.system, .german, .english]

    /// What this run started with (`MacLanguage.storedPreference` at launch).
    let launchPreference: LanguagePreference
    /// The last restart attempt failed; the pane shows `LanguageSettingsTexts.restartFailed`.
    private(set) var restartFailed = false

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let restart: @MainActor () throws -> Void

    init(settings: SettingsModel, launchPreference: LanguagePreference, restart: @escaping @MainActor () throws -> Void) {
        self.settings = settings
        self.launchPreference = launchPreference
        self.restart = restart
    }

    /// The stored choice. Reads the settings mirror, so SwiftUI tracks it.
    var preference: LanguagePreference { settings.languagePreference }

    /// True when the stored choice differs from the one this run started with.
    var needsRestart: Bool { preference != launchPreference }

    func select(_ preference: LanguagePreference) {
        settings.languagePreference = preference
    }

    /// Calls `restart`. If it throws, Gesto keeps running and `restartFailed` is set.
    func restartNow() {
        do {
            try restart()
            restartFailed = false
        } catch {
            restartFailed = true
        }
    }
}
