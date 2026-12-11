import Foundation
import Testing
@testable import GestoCore

/// Checks the real `ReleaseNotes.md` in the repository root (issue #244): it must parse without problems and
/// hold a section for every published release from v0.0.5 on. Runs with every `swift test`, so a broken file fails
/// in CI on every pull request.
@Suite("Repository ReleaseNotes.md (issue #244)")
struct ReleaseNotesRepositoryFileTests {
    /// Every published release from v0.0.5 on, newest last. Add each new release before tagging (dev-docs/releasing.md).
    static let publishedVersions = ["0.0.5", "0.0.6", "0.0.7", "0.0.8", "0.0.9", "0.1.0", "0.1.1", "0.1.2"]

    private var fileURL: URL {
        // This file lives in GestoCore/Tests/GestoCoreTests/: four levels up is the repository root.
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("ReleaseNotes.md")
    }

    private func text() throws -> String {
        try String(contentsOf: fileURL, encoding: .utf8)
    }

    @Test("The file exists and is readable")
    func readable() throws {
        _ = try text()
    }

    @Test("The file has no parser problems")
    func noProblems() throws {
        let issues = ReleaseNotesValidation.issues(in: try text(), release: nil)
        #expect(issues.map(\.description) == [])
    }

    @Test("Every published release from v0.0.5 has a section")
    func everyPublishedVersionHasSection() throws {
        let notes = ReleaseNotesParser.parse(try text()).notes
        let versions = Set(notes.sections.map(\.version.description))
        for version in Self.publishedVersions {
            #expect(versions.contains(version), "missing section for \(version)")
        }
    }

    @Test("No section is older than v0.0.5")
    func noOlderSection() throws {
        let notes = ReleaseNotesParser.parse(try text()).notes
        let floor = try #require(ReleaseVersion("0.0.5"))
        for section in notes.sections {
            #expect(!(section.version < floor), "section \(section.version) is older than 0.0.5")
        }
    }
}
