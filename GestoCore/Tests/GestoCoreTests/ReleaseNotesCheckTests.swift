import Testing
@testable import GestoCore

@Suite("Release notes check tool (issue #245)")
struct ReleaseNotesCheckTests {
    private func run(_ arguments: [String], file: String? = nil) throws -> ReleaseNotesCheck.Outcome {
        let text = try file.map { try ReleaseNotesFixtureFiles.text($0) }
        return ReleaseNotesCheck.run(arguments: arguments) { _ in text }
    }

    @Test("No arguments is a usage error")
    func noArguments() throws {
        let outcome = try run([])
        #expect(outcome.exitCode == 2)
        #expect(outcome.standardError == [ReleaseNotesCheck.usage])
    }

    @Test("An unknown option is a usage error")
    func unknownOption() throws {
        let outcome = try run(["notes.md", "--foo"])
        #expect(outcome.exitCode == 2)
        #expect(outcome.standardError.last == ReleaseNotesCheck.usage)
    }

    @Test("A file name starting with a dash is a usage error")
    func dashFileName() throws {
        #expect(try run(["--version"]).exitCode == 2)
    }

    @Test("--version without a value is a usage error")
    func versionWithoutValue() throws {
        #expect(try run(["notes.md", "--version"]).exitCode == 2)
    }

    @Test("Versions that are not X.Y.Z are rejected, with and without v")
    func invalidVersions() throws {
        for version in ["1.0", "v1.0.0", "01.0.0"] {
            let outcome = try run(["notes.md", "--version", version], file: "valid_three_versions.md")
            #expect(outcome.exitCode == 2, "version \(version)")
            #expect(outcome.standardError.first == "invalid version \"\(version)\", expected X.Y.Z")
        }
    }

    @Test("An unreadable file is exit 1")
    func unreadableFile() {
        let outcome = ReleaseNotesCheck.run(arguments: ["missing.md"]) { _ in nil }
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError == ["missing.md: cannot read the file"])
    }

    @Test("Problems are printed as file, line and reason")
    func problemsPrinted() throws {
        let text = "# T\nfoo\n## 0.1.0\n### Neu\n- a\n"
        let outcome = ReleaseNotesCheck.run(arguments: ["notes.md"]) { _ in text }
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError == ["notes.md:2: unexpected line"])
    }

    @Test("A missing release section is printed with the file name only")
    func missingReleaseSectionPrinted() throws {
        let outcome = try run(["notes.md", "--version", "9.9.9"], file: "valid_three_versions.md")
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError == ["notes.md: no section ## 9.9.9"])
    }

    @Test("A valid file is exit 0 and names the newest version")
    func validFile() throws {
        let outcome = try run(["notes.md", "--version", "0.1.1"], file: "valid_three_versions.md")
        #expect(outcome.exitCode == 0)
        #expect(outcome.standardOutput == ["ok: notes.md holds 3 sections; newest 0.1.2"])
        #expect(outcome.standardError.isEmpty)
    }

    @Test("Without --version a valid file is exit 0")
    func validFileWithoutVersion() throws {
        let outcome = try run(["notes.md"], file: "valid_single_group.md")
        #expect(outcome.exitCode == 0)
        #expect(outcome.standardOutput == ["ok: notes.md holds 1 sections; newest 0.2.0"])
    }
}
