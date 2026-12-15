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

    @Test("English headings with trailing spaces, CRLF and a byte order mark are read")
    func englishEdgeCases() {
        let text = "\u{FEFF}# What's New in Gesto  \r\n\r\n## 0.1.0  \r\n\r\n### New   \r\n- One  \r\n"
        let result = ReleaseNotesParser.parse(text, language: .english)
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.first?.groups.first?.kind == .new)
        #expect(result.notes.sections.first?.groups.first?.items == ["One"])
    }

    @Test("The title line is not checked per language")
    func titleLineIsNotChecked() {
        // Documents the rule: only the headings of the groups depend on the language, the title is any `# ` line.
        let germanTitleInEnglishFile = "# Neuerungen in Gesto\n\n## 0.1.0\n\n### New\n- One\n"
        #expect(ReleaseNotesParser.parse(germanTitleInEnglishFile, language: .english).issues.isEmpty)
    }

    @Test("A partly broken preferred file still wins with its valid sections")
    func partlyBrokenFileWins() throws {
        let broken = "# What's New in Gesto\n\n## 0.2.0\n\n### New\n- Kept\n\n## 0.1.0\n\n### Neu\n- Dropped\n"
        let english = ReleaseNotesParser.parse(broken, language: .english)
        #expect(english.issues.contains { if case .unknownGroup = $0.reason { true } else { false } })
        let german = try #require(ReleaseNotesParser.parse(
            "# Neuerungen in Gesto\n\n## 0.2.0\n\n### Neu\n- Behalten\n", language: .german
        ).notes.sections.first)
        let chosen = ReleaseNotesLocalization.choose(preferred: .english) { language in
            language == .english ? english.notes : ReleaseNotes(sections: [german])
        }
        // The release check is the guard against a broken file; the app shows what is valid.
        #expect(chosen?.sections.map(\.version.description) == ["0.2.0"])
        #expect(chosen?.sections.first?.groups.first?.items == ["Kept"])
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
