import GestoCore
import Testing

@testable import GestoLinuxKit

@Suite("LanguagePaneModel")
struct LanguagePaneModelTests {
    @Test("the drop-down index follows the preference")
    func selectedIndex() {
        #expect(LanguagePaneModel(launchPreference: .system, preference: .system).selectedIndex == 0)
        #expect(LanguagePaneModel(launchPreference: .system, preference: .german).selectedIndex == 1)
        #expect(LanguagePaneModel(launchPreference: .system, preference: .english).selectedIndex == 2)
    }

    @Test("an index out of range gives no preference")
    func preferenceAtIndex() {
        #expect(LanguagePaneModel.preference(at: 0) == .system)
        #expect(LanguagePaneModel.preference(at: 1) == .german)
        #expect(LanguagePaneModel.preference(at: 2) == .english)
        #expect(LanguagePaneModel.preference(at: -1) == nil)
        #expect(LanguagePaneModel.preference(at: 3) == nil)
    }

    @Test("a restart is needed only when the choice differs from the launch")
    func needsRestart() {
        var model = LanguagePaneModel(launchPreference: .system, preference: .system)
        #expect(!model.needsRestart)
        model.preference = .english
        #expect(model.needsRestart)
        model.preference = .system
        #expect(!model.needsRestart)
    }

    @Test("German option titles")
    func germanTitles() {
        Localization.$override.withValue(.german) {
            #expect(LanguagePaneModel(launchPreference: .system, preference: .system).optionTitles == ["Systemsprache", "Deutsch", "English"])
        }
    }

    @Test("English option titles")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(LanguagePaneModel(launchPreference: .system, preference: .system).optionTitles == ["System Language", "Deutsch", "English"])
        }
    }
}
