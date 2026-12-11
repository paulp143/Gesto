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
