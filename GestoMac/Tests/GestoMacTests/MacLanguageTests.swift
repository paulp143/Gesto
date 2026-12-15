import Foundation
import GestoCore
import Testing

@MainActor
@Suite("MacLanguage (issue #264)")
struct MacLanguageTests {
    @Test("The bundle's localizations decide for the system language")
    func systemLanguage() {
        #expect(MacLanguage.system(preferredLocalizations: ["en"]) == .english)
        #expect(MacLanguage.system(preferredLocalizations: ["de"]) == .german)
        #expect(MacLanguage.system(preferredLocalizations: ["fr"]) == .english)
        #expect(MacLanguage.system(preferredLocalizations: []) == .english)
        #expect(MacLanguage.system(preferredLocalizations: ["de-CH", "en"]) == .german)
    }

    /// A private defaults suite, so the tests never touch the real settings; removed again.
    private func withDefaults(settings: GestoSettings?, _ body: (UserDefaults) throws -> Void) throws {
        let name = "MacLanguageTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        if let settings {
            defaults.set(try settings.encodedData(), forKey: UserDefaultsSettingsStorage.key)
        }
        try body(defaults)
    }

    @Test("Without stored settings the preference is the system language")
    func noStoredSettings() throws {
        try withDefaults(settings: nil) { defaults in
            #expect(MacLanguage.storedPreference(defaults: defaults) == .system)
            #expect(MacLanguage.launchLanguage(defaults: defaults, preferredLocalizations: ["de"]) == .german)
            #expect(MacLanguage.launchLanguage(defaults: defaults, preferredLocalizations: ["fr"]) == .english)
        }
    }

    @Test("A stored preference wins over the system language")
    func storedPreferenceWins() throws {
        try withDefaults(settings: GestoSettings(languagePreference: .english)) { defaults in
            #expect(MacLanguage.storedPreference(defaults: defaults) == .english)
            #expect(MacLanguage.launchLanguage(defaults: defaults, preferredLocalizations: ["de"]) == .english)
        }
        try withDefaults(settings: GestoSettings(languagePreference: .german)) { defaults in
            #expect(MacLanguage.launchLanguage(defaults: defaults, preferredLocalizations: ["en"]) == .german)
        }
    }

    @Test("The stored value system asks the bundle")
    func storedSystem() throws {
        try withDefaults(settings: GestoSettings()) { defaults in
            #expect(MacLanguage.launchLanguage(defaults: defaults, preferredLocalizations: ["fr"]) == .english)
            #expect(MacLanguage.launchLanguage(defaults: defaults, preferredLocalizations: ["de"]) == .german)
        }
    }
}
