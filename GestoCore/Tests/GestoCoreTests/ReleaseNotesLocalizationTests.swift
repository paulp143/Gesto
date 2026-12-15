import Testing
@testable import GestoCore

@Suite("Release notes selection (issue #266)")
struct ReleaseNotesLocalizationTests {
    private func notes(_ marker: String) throws -> ReleaseNotes {
        let version = try #require(ReleaseVersion("0.1.0"))
        return ReleaseNotes(sections: [
            ReleaseNotesSection(version: version, groups: [ReleaseNotesGroup(kind: .new, items: [marker])]),
        ])
    }

    private func items(_ notes: ReleaseNotes?) -> [String]? {
        notes?.sections.first?.groups.first?.items
    }

    @Test func fileNamesAndTitles() {
        #expect(ReleaseNotesLocalization.fileName(for: .german) == "ReleaseNotes.md")
        #expect(ReleaseNotesLocalization.fileName(for: .english) == "ReleaseNotes.en.md")
        #expect(ReleaseNotesLocalization.title(in: .german) == "Neuerungen in Gesto")
        #expect(ReleaseNotesLocalization.title(in: .english) == "What's New in Gesto")
    }

    @Test func preferredLanguageWinsAndTheOtherIsNotLoaded() throws {
        let german = try notes("de")
        let english = try notes("en")
        var loaded: [Language] = []
        let chosen = ReleaseNotesLocalization.choose(preferred: .english) { language in
            loaded.append(language)
            return language == .german ? german : english
        }
        #expect(items(chosen) == ["en"])
        #expect(loaded == [.english])
    }

    @Test func missingPreferredFileFallsBackToTheOther() throws {
        let german = try notes("de")
        let chosen = ReleaseNotesLocalization.choose(preferred: .english) { $0 == .german ? german : nil }
        #expect(items(chosen) == ["de"])
    }

    @Test func emptyPreferredNotesFallBackToTheOther() throws {
        let german = try notes("de")
        let chosen = ReleaseNotesLocalization.choose(preferred: .english) {
            $0 == .german ? german : ReleaseNotes(sections: [])
        }
        #expect(items(chosen) == ["de"])
    }

    @Test func germanPreferredFallsBackToEnglish() throws {
        let english = try notes("en")
        let chosen = ReleaseNotesLocalization.choose(preferred: .german) { $0 == .english ? english : nil }
        #expect(items(chosen) == ["en"])
    }

    @Test func nothingLoadsGivesNil() {
        #expect(ReleaseNotesLocalization.choose(preferred: .english) { _ in nil } == nil)
        #expect(ReleaseNotesLocalization.choose(preferred: .german) { _ in ReleaseNotes(sections: []) } == nil)
    }

    @Test func loadIsCalledAtMostTwice() throws {
        var calls = 0
        _ = ReleaseNotesLocalization.choose(preferred: .english) { _ in
            calls += 1
            return nil
        }
        #expect(calls == 2)
    }
}
