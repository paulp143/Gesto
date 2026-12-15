import Testing
@testable import GestoCore

@Suite("Release notes parity (issue #266)")
struct ReleaseNotesParityTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    private func section(_ string: String, _ groups: [(ReleaseNotesGroupKind, Int)]) -> ReleaseNotesSection {
        ReleaseNotesSection(
            version: version(string),
            groups: groups.map { kind, count in
                ReleaseNotesGroup(kind: kind, items: (0..<count).map { "item \($0)" })
            }
        )
    }

    private func parsed(_ fixture: String, _ language: Language) throws -> ReleaseNotes {
        ReleaseNotesParser.parse(try ReleaseNotesFixtureFiles.text(fixture), language: language).notes
    }

    @Test func sameStructureHasNoIssues() throws {
        let german = try parsed("valid_three_versions.md", .german)
        let english = try parsed("valid_three_versions.en.md", .english)
        #expect(ReleaseNotesParity.issues(german: german, english: english).isEmpty)
    }

    @Test func sectionMissingInEnglish() throws {
        let german = try parsed("valid_three_versions.md", .german)
        let english = try parsed("parity_missing_section.en.md", .english)
        #expect(ReleaseNotesParity.issues(german: german, english: english) == [
            ReleaseNotesIssue(line: nil, reason: .sectionOnlyIn(version("0.1.1"), .german)),
        ])
    }

    @Test func sectionMissingInGerman() throws {
        let german = try parsed("parity_missing_section.en.md", .english)
        let english = try parsed("valid_three_versions.en.md", .english)
        #expect(ReleaseNotesParity.issues(german: german, english: english) == [
            ReleaseNotesIssue(line: nil, reason: .sectionOnlyIn(version("0.1.1"), .english)),
        ])
    }

    @Test func differentGroups() throws {
        let german = ReleaseNotes(sections: [section("0.2.0", [(.new, 1)])])
        let english = ReleaseNotes(sections: [section("0.2.0", [(.fixed, 1)])])
        #expect(ReleaseNotesParity.issues(german: german, english: english) == [
            ReleaseNotesIssue(line: nil, reason: .groupsDiffer(version("0.2.0"))),
        ])
    }

    @Test func differentItemCount() throws {
        let german = try parsed("valid_three_versions.md", .german)
        let english = try parsed("parity_item_count.en.md", .english)
        #expect(ReleaseNotesParity.issues(german: german, english: english) == [
            ReleaseNotesIssue(line: nil, reason: .itemCountDiffers(version("0.1.2"), .new)),
        ])
    }

    @Test func orderIsGermanSectionsThenEnglishOnly() throws {
        let german = ReleaseNotes(sections: [
            section("0.3.0", [(.new, 1)]),
            section("0.2.0", [(.new, 1), (.fixed, 2)]),
        ])
        let english = ReleaseNotes(sections: [
            section("0.2.0", [(.new, 2), (.fixed, 1)]),
            section("0.1.0", [(.new, 1)]),
        ])
        #expect(ReleaseNotesParity.issues(german: german, english: english).map(\.reason) == [
            .sectionOnlyIn(version("0.3.0"), .german),
            .itemCountDiffers(version("0.2.0"), .new),
            .itemCountDiffers(version("0.2.0"), .fixed),
            .sectionOnlyIn(version("0.1.0"), .english),
        ])
    }

    @Test func descriptions() throws {
        let v = version("0.2.0")
        #expect(ReleaseNotesIssue.Reason.sectionOnlyIn(v, .german).description
            == "section 0.2.0 exists only in the German file")
        #expect(ReleaseNotesIssue.Reason.sectionOnlyIn(v, .english).description
            == "section 0.2.0 exists only in the English file")
        #expect(ReleaseNotesIssue.Reason.groupsDiffer(v).description
            == "section 0.2.0 has different groups in the two files")
        #expect(ReleaseNotesIssue.Reason.itemCountDiffers(v, .improved).description
            == "group Verbessert/Improved of section 0.2.0 has a different number of items in the two files")
    }

    /// `ReleaseNotes(sections:)` is public, so a caller can build a value with a repeated version although the parser never
    /// does. The comparison must not trap on it: the first section of a version counts.
    @Test func repeatedVersionsDoNotTrap() {
        let first = section("0.2.0", [(.new, 1)])
        let repeated = section("0.2.0", [(.fixed, 5)])
        let german = ReleaseNotes(sections: [first])
        let english = ReleaseNotes(sections: [first, repeated])
        #expect(ReleaseNotesParity.issues(german: german, english: english).isEmpty)
    }
}
