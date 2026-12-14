import Testing
@testable import GestoCore

@Suite("Language (issue #262)")
struct LanguageTests {
    @Test(arguments: ["de", "de-CH", "de_AT.UTF-8@euro", "DE"])
    func germanTags(tag: String) {
        #expect(Language(languageTag: tag) == .german)
    }

    @Test(arguments: ["en", "en-GB", "en_US.UTF-8", "EN_us"])
    func englishTags(tag: String) {
        #expect(Language(languageTag: tag) == .english)
    }

    @Test(arguments: ["fr", "fr_FR.UTF-8", "", "C", "deu"])
    func otherTagsGiveNil(tag: String) {
        #expect(Language(languageTag: tag) == nil)
    }

    @Test func preferredLanguages() {
        #expect(Language.resolve(preferredLanguages: ["fr", "en"]) == .english)
        #expect(Language.resolve(preferredLanguages: ["fr", "de-AT", "en"]) == .german)
        #expect(Language.resolve(preferredLanguages: []) == .english)
        #expect(Language.resolve(preferredLanguages: ["fr"]) == .english)
    }

    @Test func environmentWithoutLocaleFallsBack() {
        #expect(Language.resolve(environment: [:]) == .english)
        #expect(Language.resolve(environment: ["LANG": ""]) == .english)
        #expect(Language.resolve(environment: ["LANG": "C"]) == .english)
        #expect(Language.resolve(environment: ["LANG": "C.UTF-8"]) == .english)
        #expect(Language.resolve(environment: ["LANG": "POSIX"]) == .english)
        #expect(Language.resolve(environment: ["LANG": "fr_FR.UTF-8"]) == .english)
    }

    @Test func environmentOrderOfVariables() {
        #expect(Language.resolve(environment: ["LANG": "de_DE.UTF-8"]) == .german)
        #expect(Language.resolve(environment: ["LANG": "en_US.UTF-8", "LC_ALL": "de_DE.UTF-8"]) == .german)
        #expect(Language.resolve(environment: ["LANG": "en_US.UTF-8", "LC_MESSAGES": "de_DE.UTF-8"]) == .german)
        #expect(Language.resolve(environment: ["LC_ALL": "", "LANG": "de_DE.UTF-8"]) == .german)
    }

    @Test func languageVariable() {
        #expect(Language.resolve(environment: ["LANG": "de_DE.UTF-8", "LANGUAGE": "fr:en"]) == .english)
        #expect(Language.resolve(environment: ["LANG": "de_DE.UTF-8", "LANGUAGE": "fr"]) == .german)
        #expect(Language.resolve(environment: ["LANG": "C", "LANGUAGE": "de"]) == .english)
        #expect(Language.resolve(environment: ["LANG": "de_DE.UTF-8", "LANGUAGE": "::en"]) == .english)
    }

    @Test func fallbackAndCases() {
        #expect(Language.fallback == .english)
        #expect(Language.allCases.map(\.rawValue) == ["de", "en"])
    }
}
