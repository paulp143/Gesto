import Testing
@testable import GestoCore

@Suite("Release notes selection (issue #241)")
struct ReleaseNotesSelectionTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    private func section(_ string: String) -> ReleaseNotesSection {
        ReleaseNotesSection(version: version(string), groups: [ReleaseNotesGroup(kind: .new, items: [string])])
    }

    /// Newest first, as the parser delivers it.
    private var notes: ReleaseNotes {
        ReleaseNotes(sections: [section("0.1.2"), section("0.1.1"), section("0.1.0"), section("0.0.9")])
    }

    private func versions(_ sections: [ReleaseNotesSection]) -> [String] {
        sections.map { $0.version.description }
    }

    @Test("All keeps the file order")
    func allKeepsOrder() {
        #expect(versions(notes.sections(for: .all)) == ["0.1.2", "0.1.1", "0.1.0", "0.0.9"])
    }

    @Test("Newer than a version includes the upper bound and excludes the lower one")
    func newerBounds() {
        let selected = notes.sections(for: .newer(than: version("0.0.9"), upTo: version("0.1.1")))
        #expect(versions(selected) == ["0.1.1", "0.1.0"])
    }

    @Test("The same version as the lower bound selects nothing")
    func sameVersionSelectsNothing() {
        #expect(notes.sections(for: .newer(than: version("0.1.2"), upTo: version("0.1.2"))).isEmpty)
    }

    @Test("Jumping over several versions selects all sections in between")
    func jumpOverSeveralVersions() {
        let selected = notes.sections(for: .newer(than: version("0.0.8"), upTo: version("0.1.2")))
        #expect(versions(selected) == ["0.1.2", "0.1.1", "0.1.0", "0.0.9"])
    }

    @Test("A section above the upper bound is left out")
    func sectionAboveUpperBound() {
        let selected = notes.sections(for: .newer(than: version("0.0.8"), upTo: version("0.1.0")))
        #expect(versions(selected) == ["0.1.0", "0.0.9"])
    }

    @Test("Only selects the exact version")
    func onlyExactVersion() {
        #expect(versions(notes.sections(for: .only(version("0.1.1")))) == ["0.1.1"])
    }

    @Test("Only without a matching section selects nothing")
    func onlyWithoutMatch() {
        #expect(notes.sections(for: .only(version("0.2.0"))).isEmpty)
    }
}
