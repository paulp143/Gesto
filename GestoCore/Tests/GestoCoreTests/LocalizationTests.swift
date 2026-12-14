import Testing
@testable import GestoCore

/// `Localization.configure` is not tested on the global state: tests run in parallel, and a configured English
/// would break every German expectation. `ConfiguredLanguage` is tested on its own instance instead.
@Suite("Localization (issue #262)")
struct LocalizationTests {
    @Test func defaultIsGerman() {
        #expect(Localization.language == .german)
    }

    @Test func overrideSelectsEnglishInsideTheBlock() {
        Localization.$override.withValue(.english) {
            #expect(Localization.language == .english)
            #expect(Localization.text(de: "Ja", en: "Yes") == "Yes")
        }
    }

    @Test func overrideDoesNotLeakOutOfTheBlock() {
        Localization.$override.withValue(.english) {}
        #expect(Localization.language == .german)
        #expect(Localization.text(de: "Ja", en: "Yes") == "Ja")
    }

    @Test func textForGivenLanguage() {
        #expect(Localization.text(de: "Ja", en: "Yes", in: .german) == "Ja")
        #expect(Localization.text(de: "Ja", en: "Yes", in: .english) == "Yes")
    }

    @Test func configuredLanguageStoresTheValue() {
        let configured = ConfiguredLanguage()
        #expect(configured.get() == .german)
        configured.set(.english)
        #expect(configured.get() == .english)
        configured.set(.german)
        #expect(configured.get() == .german)
    }

    @Test func structuredTaskInheritsTheOverride() async {
        let language = await Localization.$override.withValue(.english) {
            await Task { Localization.language }.value
        }
        #expect(language == .english)
    }
}
