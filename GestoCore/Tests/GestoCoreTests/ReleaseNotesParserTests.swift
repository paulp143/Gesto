import Foundation
import Testing
@testable import GestoCore

/// Loader for the release notes fixtures in `ReleaseNotesFixtures/` (issue #241).
enum ReleaseNotesFixtureFiles {
    static func text(_ name: String) throws -> String {
        guard let directory = Bundle.module.url(forResource: "ReleaseNotesFixtures", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }
}

@Suite("Release notes parser (issue #241)")
struct ReleaseNotesParserTests {
    private func parse(_ fixture: String) throws -> ReleaseNotesParseResult {
        ReleaseNotesParser.parse(try ReleaseNotesFixtureFiles.text(fixture))
    }

    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    private func issue(_ line: Int?, _ reason: ReleaseNotesIssue.Reason) -> ReleaseNotesIssue {
        ReleaseNotesIssue(line: line, reason: reason)
    }

    // MARK: Valid fixtures

    @Test("Three versions with all groups are read exactly")
    func validThreeVersions() throws {
        let result = try parse("valid_three_versions.md")
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections == [
            ReleaseNotesSection(version: version("0.1.2"), groups: [
                ReleaseNotesGroup(kind: .new, items: ["First new item", "Second new item"]),
                ReleaseNotesGroup(kind: .improved, items: ["Improved item"]),
                ReleaseNotesGroup(kind: .fixed, items: ["Fixed item"]),
            ]),
            ReleaseNotesSection(version: version("0.1.1"), groups: [
                ReleaseNotesGroup(kind: .fixed, items: ["Fixed in 0.1.1"]),
            ]),
            ReleaseNotesSection(version: version("0.0.5"), groups: [
                ReleaseNotesGroup(kind: .new, items: ["Old feature"]),
            ]),
        ])
    }

    @Test("A single group is read")
    func validSingleGroup() throws {
        let result = try parse("valid_single_group.md")
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections == [
            ReleaseNotesSection(version: version("0.2.0"), groups: [
                ReleaseNotesGroup(kind: .new, items: ["One item"]),
            ]),
        ])
    }

    @Test("Umlauts and dashes in items are kept unchanged")
    func unicodeItems() throws {
        let result = try parse("unicode_items.md")
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.first?.groups.first?.items == ["Größere Ansicht – ä ö ü ß"])
    }

    // MARK: Invalid fixtures: exact problems, only valid parts kept

    @Test("Missing title is reported at file level")
    func missingTitle() throws {
        let result = try parse("missing_title.md")
        #expect(result.issues == [issue(nil, .missingTitle)])
        #expect(result.notes.sections.count == 1)
    }

    @Test("A title without sections is reported as no sections")
    func noSections() throws {
        let result = try parse("no_sections.md")
        #expect(result.issues == [issue(nil, .noSections)])
        #expect(result.notes.sections.isEmpty)
    }

    @Test("Invalid version headings are reported and their sections dropped")
    func invalidHeading() throws {
        let result = try parse("invalid_heading.md")
        #expect(result.issues == [
            issue(3, .invalidVersionHeading("v0.1.2")),
            issue(7, .invalidVersionHeading("0.1")),
            issue(11, .invalidVersionHeading("0.1.2 (2026-12-11)")),
            issue(15, .invalidVersionHeading("01.0.0")),
        ])
        #expect(result.notes.sections.map(\.version) == [version("0.0.9")])
    }

    @Test("A version that is not lower than the one above is reported and dropped")
    func notDescending() throws {
        let result = try parse("not_descending.md")
        #expect(result.issues == [
            issue(5, .versionNotDescending(version("0.1.2"), previous: version("0.1.1"))),
        ])
        #expect(result.notes.sections.map(\.version) == [version("0.1.1")])
    }

    @Test("A repeated version is reported and the second section dropped")
    func duplicateVersion() throws {
        let result = try parse("duplicate_version.md")
        #expect(result.issues == [
            issue(5, .versionNotDescending(version("0.1.0"), previous: version("0.1.0"))),
        ])
        #expect(result.notes.sections.count == 1)
        #expect(result.notes.sections.first?.groups.first?.items == ["First"])
    }

    @Test("An unknown group is reported and its items skipped")
    func unknownGroup() throws {
        let result = try parse("unknown_group.md")
        #expect(result.issues == [issue(5, .unknownGroup("Entfernt", expected: .german))])
        #expect(result.notes.sections == [
            ReleaseNotesSection(version: version("0.1.0"), groups: [
                ReleaseNotesGroup(kind: .new, items: ["a"]),
            ]),
        ])
    }

    @Test("Groups out of order or repeated are reported and their items skipped")
    func groupOrder() throws {
        let result = try parse("group_order.md")
        #expect(result.issues == [
            issue(5, .groupOutOfOrder(.new)),
            issue(7, .groupOutOfOrder(.new)),
        ])
        #expect(result.notes.sections == [
            ReleaseNotesSection(version: version("0.1.0"), groups: [
                ReleaseNotesGroup(kind: .fixed, items: ["a"]),
            ]),
        ])
    }

    @Test("Empty groups and sections are reported, the valid group is kept")
    func emptyGroupAndSection() throws {
        let result = try parse("empty_group_and_section.md")
        #expect(result.issues == [
            issue(3, .emptyGroup(.new)),
            issue(6, .emptySection(version("0.0.9"))),
            issue(7, .emptyGroup(.new)),
        ])
        #expect(result.notes.sections == [
            ReleaseNotesSection(version: version("0.1.0"), groups: [
                ReleaseNotesGroup(kind: .fixed, items: ["a"]),
            ]),
        ])
    }

    @Test("Stray lines are reported; the valid parts stay")
    func strayLines() throws {
        let result = try parse("stray_lines.md")
        #expect(result.issues == [
            issue(2, .groupOutsideSection),
            issue(4, .unexpectedLine),
            issue(6, .itemOutsideGroup),
            issue(9, .unexpectedLine),
            issue(10, .unexpectedLine),
            issue(11, .unexpectedLine),
        ])
        #expect(result.notes.sections == [
            ReleaseNotesSection(version: version("0.1.0"), groups: [
                ReleaseNotesGroup(kind: .new, items: ["ok"]),
            ]),
        ])
    }

    @Test("Inline markup is reported but the items are kept")
    func inlineMarkup() throws {
        let result = try parse("inline_markup.md")
        #expect(result.issues == [
            issue(4, .inlineMarkup),
            issue(5, .inlineMarkup),
            issue(6, .inlineMarkup),
        ])
        #expect(result.notes.sections.first?.groups.first?.items.count == 3)
    }

    @Test("An empty item is reported and not kept")
    func emptyItem() throws {
        let result = try parse("empty_item.md")
        #expect(result.issues == [issue(4, .emptyItem)])
        #expect(result.notes.sections.first?.groups.first?.items == ["Real item"])
    }

    // MARK: Inline text

    @Test("CRLF line endings read like LF")
    func crlf() {
        let lf = ReleaseNotesParser.parse("# T\n## 0.1.0\n### Neu\n- a\n")
        let crlf = ReleaseNotesParser.parse("# T\r\n## 0.1.0\r\n### Neu\r\n- a\r\n")
        #expect(crlf == lf)
        #expect(crlf.issues.isEmpty)
    }

    @Test("A byte order mark at the start is ignored")
    func byteOrderMark() {
        let result = ReleaseNotesParser.parse("\u{FEFF}# T\n## 0.1.0\n### Neu\n- a\n")
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.count == 1)
    }

    @Test("Trailing spaces are ignored")
    func trailingSpaces() {
        let result = ReleaseNotesParser.parse("# T   \n## 0.1.0   \n### Neu  \n- a   \n")
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.first?.groups.first?.items == ["a"])
    }

    @Test("An empty string reports a missing title and no sections")
    func emptyString() {
        let result = ReleaseNotesParser.parse("")
        #expect(result.issues == [issue(nil, .missingTitle), issue(nil, .noSections)])
        #expect(result.notes.sections.isEmpty)
    }

    @Test("A problem describes itself in English with its line number")
    func descriptionText() {
        let result = ReleaseNotesParser.parse("# T\nfoo\n")
        let text = result.issues.map(\.description)
        #expect(text.contains("line 2: unexpected line"))
    }

    @Test("Malformed lines are reported at their line")
    func malformedLines() {
        let cases: [(text: String, line: Int, reason: ReleaseNotesIssue.Reason)] = [
            ("# T\n##0.1.0\n### Neu\n- a\n", 2, .unexpectedLine),
            ("# T\n## v0.1.0\n### Neu\n- a\n", 2, .invalidVersionHeading("v0.1.0")),
            ("# T\n## 0.1.0\n### Neu\n-\n- a\n", 4, .emptyItem),
            ("# T\n## 0.1.0\n### Neu\n\t- a\n", 4, .unexpectedLine),
        ]
        for testCase in cases {
            let result = ReleaseNotesParser.parse(testCase.text)
            #expect(
                result.issues.contains(ReleaseNotesIssue(line: testCase.line, reason: testCase.reason)),
                "\(testCase.text.debugDescription) should report \(testCase.reason) at line \(testCase.line)"
            )
        }
    }

    @Test("A lone carriage return ends a line like a newline")
    func loneCarriageReturn() {
        let result = ReleaseNotesParser.parse("# T\r## 0.1.0\r### Neu\r- a\r")
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.first?.groups.first?.items == ["a"])
    }

    @Test("Five hundred sections are read without problems")
    func manySections() {
        var text = "# Neuerungen in Gesto\n"
        for number in stride(from: 500, through: 1, by: -1) {
            text += "\n## 0.0.\(number)\n\n### Neu\n- Item \(number)\n"
        }
        let result = ReleaseNotesParser.parse(text)
        #expect(result.issues.isEmpty)
        #expect(result.notes.sections.count == 500)
        #expect(result.notes.sections.first?.version == version("0.0.500"))
        #expect(result.notes.sections.last?.version == version("0.0.1"))
    }
}
