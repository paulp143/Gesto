import Testing
@testable import GestoCore

@Suite("Release notes validation (issue #245)")
struct ReleaseNotesValidationTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    @Test("A valid file with the release section has no problems")
    func releaseSectionPresent() throws {
        let text = try ReleaseNotesFixtureFiles.text("valid_three_versions.md")
        #expect(ReleaseNotesValidation.issues(in: text, release: version("0.1.2")).isEmpty)
    }

    @Test("Without a release version only parser problems are reported")
    func noReleaseVersion() throws {
        let text = try ReleaseNotesFixtureFiles.text("valid_three_versions.md")
        #expect(ReleaseNotesValidation.issues(in: text, release: nil).isEmpty)
    }

    @Test("A missing release section is reported")
    func missingReleaseSection() throws {
        let text = try ReleaseNotesFixtureFiles.text("valid_three_versions.md")
        #expect(ReleaseNotesValidation.issues(in: text, release: version("9.9.9")) == [
            ReleaseNotesIssue(line: nil, reason: .missingReleaseSection(version("9.9.9"))),
        ])
    }

    @Test("A release section that only exists as invalid heading counts as missing")
    func releaseOnlyInvalidHeading() throws {
        let text = try ReleaseNotesFixtureFiles.text("invalid_heading.md")
        let issues = ReleaseNotesValidation.issues(in: text, release: version("0.1.2"))
        #expect(issues.contains(ReleaseNotesIssue(line: nil, reason: .missingReleaseSection(version("0.1.2")))))
    }

    @Test("Parser problems are passed through")
    func parserProblemsPassThrough() throws {
        let text = try ReleaseNotesFixtureFiles.text("not_descending.md")
        let issues = ReleaseNotesValidation.issues(in: text, release: nil)
        #expect(issues == [
            ReleaseNotesIssue(line: 5, reason: .versionNotDescending(version("0.1.2"), previous: version("0.1.1"))),
        ])
    }
}

@Suite("Release notes validation of both files (issue #266)")
struct ReleaseNotesPairValidationTests {
    private func version(_ string: String) throws -> ReleaseVersion {
        try #require(ReleaseVersion(string))
    }

    @Test("A matching pair has no problems")
    func matchingPair() throws {
        let german = try ReleaseNotesFixtureFiles.text("valid_three_versions.md")
        let english = try ReleaseNotesFixtureFiles.text("valid_three_versions.en.md")
        let result = ReleaseNotesValidation.issues(german: german, english: english, release: try version("0.1.2"))
        #expect(result.isEmpty)
    }

    @Test("A release section that only the German file lacks is reported for that file and as a difference")
    func releaseMissingInOneFile() throws {
        let german = try ReleaseNotesFixtureFiles.text("valid_three_versions.md")
        let english = try ReleaseNotesFixtureFiles.text("parity_missing_section.en.md")
        let result = ReleaseNotesValidation.issues(german: german, english: english, release: try version("0.1.1"))
        #expect(result.german.isEmpty)
        let missing = try version("0.1.1")
        #expect(result.english == [ReleaseNotesIssue(line: nil, reason: .missingReleaseSection(missing))])
        #expect(result.parity == [ReleaseNotesIssue(line: nil, reason: .sectionOnlyIn(missing, .german))])
        #expect(!result.isEmpty)
    }

    @Test("German headings in the English file are reported in English terms")
    func germanHeadingInEnglishFile() throws {
        let german = try ReleaseNotesFixtureFiles.text("valid_three_versions.md")
        let english = try ReleaseNotesFixtureFiles.text("unknown_group.en.md")
        let result = ReleaseNotesValidation.issues(german: german, english: english, release: nil)
        #expect(result.english.contains(ReleaseNotesIssue(line: 5, reason: .unknownGroup("Neu", expected: .english))))
    }

    @Test("One file in a given language")
    func singleFileInLanguage() throws {
        let english = try ReleaseNotesFixtureFiles.text("valid_three_versions.en.md")
        #expect(ReleaseNotesValidation.issues(in: english, language: .english, release: nil).isEmpty)
        #expect(!ReleaseNotesValidation.issues(in: english, language: .german, release: nil).isEmpty)
    }
}
