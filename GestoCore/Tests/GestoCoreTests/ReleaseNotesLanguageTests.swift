import Testing
@testable import GestoCore

@Suite("Release notes in two languages (issue #266)")
struct ReleaseNotesLanguageTests {
    @Test("Group headings per language", arguments: [
        (ReleaseNotesGroupKind.new, Language.german, "Neu"),
        (.improved, .german, "Verbessert"),
        (.fixed, .german, "Behoben"),
        (.new, .english, "New"),
        (.improved, .english, "Improved"),
        (.fixed, .english, "Fixed"),
    ])
    func headings(kind: ReleaseNotesGroupKind, language: Language, heading: String) {
        #expect(kind.heading(in: language) == heading)
        #expect(ReleaseNotesGroupKind(heading: heading, in: language) == kind)
    }

    @Test func headingOfTheOtherLanguageIsUnknown() {
        #expect(ReleaseNotesGroupKind(heading: "New", in: .german) == nil)
        #expect(ReleaseNotesGroupKind(heading: "Neu", in: .english) == nil)
        #expect(ReleaseNotesGroupKind(heading: "", in: .english) == nil)
    }

    @Test func englishFileParsesInEnglish() throws {
        let text = try ReleaseNotesFixtureFiles.text("valid_three_versions.en.md")
        let result = ReleaseNotesParser.parse(text, language: .english)
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.count == 3)
        #expect(result.notes.sections.first?.groups.map(\.kind) == [.new, .improved, .fixed])
    }

    @Test func englishFileInGermanReportsItsHeadings() throws {
        let text = try ReleaseNotesFixtureFiles.text("valid_three_versions.en.md")
        let result = ReleaseNotesParser.parse(text)
        let unknown = result.issues.filter { if case .unknownGroup = $0.reason { true } else { false } }
        #expect(unknown.contains { $0.reason == .unknownGroup("New", expected: .german) })
        #expect(unknown.allSatisfy { if case .unknownGroup(_, expected: .german) = $0.reason { true } else { false } })
        #expect(result.notes.sections.isEmpty)
    }

    @Test func germanHeadingInEnglishFile() throws {
        let text = try ReleaseNotesFixtureFiles.text("unknown_group.en.md")
        let result = ReleaseNotesParser.parse(text, language: .english)
        #expect(result.issues == [ReleaseNotesIssue(line: 5, reason: .unknownGroup("Neu", expected: .english))])
        #expect(result.issues.first?.description == #"line 5: unknown group "Neu", expected New, Improved or Fixed"#)
    }

    @Test func germanDescriptionIsUnchanged() {
        let reason = ReleaseNotesIssue.Reason.unknownGroup("Entfernt", expected: .german)
        #expect(reason.description == #"unknown group "Entfernt", expected Neu, Verbessert or Behoben"#)
    }

    @Test func groupReasonsNameBothLanguages() {
        #expect(ReleaseNotesIssue.Reason.emptyGroup(.new).description == "group Neu/New has no items")
        #expect(ReleaseNotesIssue.Reason.groupOutOfOrder(.fixed).description
            == "group Behoben/Fixed is out of order or repeated")
    }
}
