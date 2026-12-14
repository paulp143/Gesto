import Foundation
import Testing
@testable import GestoCore

@Suite("LanguagePreference (issue #262)")
struct LanguagePreferenceTests {
    @Test func systemAsksTheClosureOnce() {
        var calls = 0
        let language = LanguagePreference.system.resolve {
            calls += 1
            return .german
        }
        #expect(language == .german)
        #expect(calls == 1)
    }

    @Test func fixedPreferencesNeverAskTheClosure() {
        var calls = 0
        let german = LanguagePreference.german.resolve { calls += 1; return .english }
        let english = LanguagePreference.english.resolve { calls += 1; return .german }
        #expect(german == .german)
        #expect(english == .english)
        #expect(calls == 0)
    }

    @Test(arguments: [
        (nil as String?, LanguagePreference.system),
        ("{", .system),
        ("{}", .system),
        (#"{"language":"de"}"#, .german),
        (#"{"language":"en"}"#, .english),
        (#"{"language":"system"}"#, .system),
        (#"{"language":"fr"}"#, .system),
        (#"{"language":5}"#, .system),
        (#"{"language":null}"#, .system),
    ])
    func storedReadsOnlyTheLanguageField(json: String?, expected: LanguagePreference) {
        let data = json.map { Data($0.utf8) }
        #expect(LanguagePreference.stored(inSettingsData: data) == expected)
    }

    @Test func storedReadsCompleteSettingsData() throws {
        let data = try GestoSettings(languagePreference: .english).encodedData()
        #expect(LanguagePreference.stored(inSettingsData: data) == .english)
    }

    @Test func settingsTextsGerman() {
        #expect(LanguageSettingsTexts.sectionTitle == "Sprache")
        #expect(LanguageSettingsTexts.optionTitle(.system) == "Systemsprache")
        #expect(LanguageSettingsTexts.optionTitle(.german) == "Deutsch")
        #expect(LanguageSettingsTexts.optionTitle(.english) == "English")
        #expect(LanguageSettingsTexts.restartHint == "Wird nach dem Neustart von Gesto übernommen.")
        #expect(LanguageSettingsTexts.restartButton == "Jetzt neu starten")
        #expect(LanguageSettingsTexts.restartFailed
            == "Gesto konnte nicht neu gestartet werden. Bitte beenden und wieder öffnen.")
    }

    @Test func settingsTextsEnglish() {
        Localization.$override.withValue(.english) {
            #expect(LanguageSettingsTexts.sectionTitle == "Language")
            #expect(LanguageSettingsTexts.optionTitle(.system) == "System Language")
            #expect(LanguageSettingsTexts.optionTitle(.german) == "Deutsch")
            #expect(LanguageSettingsTexts.optionTitle(.english) == "English")
            #expect(LanguageSettingsTexts.restartHint == "Takes effect after Gesto restarts.")
            #expect(LanguageSettingsTexts.restartButton == "Restart Now")
            #expect(LanguageSettingsTexts.restartFailed
                == "Gesto could not restart. Please quit and open it again.")
        }
    }
}
