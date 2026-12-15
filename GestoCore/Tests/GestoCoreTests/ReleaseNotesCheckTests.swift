import Testing
@testable import GestoCore

@Suite("Release notes check tool (issues #245, #266)")
struct ReleaseNotesCheckTests {
    /// Runs the tool with the fixture texts `files` by path; a path that is not in `files` cannot be read.
    private func run(_ arguments: [String], files: [String: String] = [:]) -> ReleaseNotesCheck.Outcome {
        ReleaseNotesCheck.run(arguments: arguments) { files[$0] }
    }

    private func fixtures(german: String = "valid_three_versions.md", english: String = "valid_three_versions.en.md") throws
        -> [String: String]
    {
        [
            "de.md": try ReleaseNotesFixtureFiles.text(german),
            "en.md": try ReleaseNotesFixtureFiles.text(english),
        ]
    }

    @Test("No arguments is a usage error")
    func noArguments() {
        let outcome = run([])
        #expect(outcome.exitCode == 2)
        #expect(outcome.standardError == [ReleaseNotesCheck.usage])
        #expect(ReleaseNotesCheck.usage == "usage: ReleaseNotesCheck <german-file> <english-file> [--version X.Y.Z]")
    }

    @Test("One or three arguments are usage errors")
    func wrongArgumentCount() throws {
        let files = try fixtures()
        #expect(run(["de.md"], files: files).exitCode == 2)
        #expect(run(["de.md", "en.md", "--version"], files: files).exitCode == 2)
    }

    @Test("The same file twice is a usage error")
    func sameFileTwice() throws {
        let outcome = run(["de.md", "de.md"], files: try fixtures())
        #expect(outcome.exitCode == 2)
        #expect(outcome.standardError == [
            "the German and the English file must be two different files",
            ReleaseNotesCheck.usage,
        ])
    }

    @Test("An empty English file reports every German version as missing in English")
    func emptyEnglishFile() throws {
        var files = try fixtures()
        files["en.md"] = ""
        let outcome = run(["de.md", "en.md"], files: files)
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError.contains("en.md: missing title line \"# …\""))
        #expect(outcome.standardError.contains("en.md: no version sections"))
        for version in ["0.1.2", "0.1.1", "0.0.5"] {
            #expect(outcome.standardError.contains("de.md / en.md: section \(version) exists only in the German file"))
        }
    }

    @Test("Both files lack the release section: each message names its file")
    func releaseMissingInBothFiles() throws {
        let outcome = run(["de.md", "en.md", "--version", "9.9.9"], files: try fixtures())
        #expect(outcome.standardError == ["de.md: no section ## 9.9.9", "en.md: no section ## 9.9.9"])
    }

    @Test("An unknown option is a usage error")
    func unknownOption() throws {
        let outcome = run(["de.md", "en.md", "--foo", "1.0.0"], files: try fixtures())
        #expect(outcome.exitCode == 2)
        #expect(outcome.standardError.last == ReleaseNotesCheck.usage)
    }

    @Test("A file name starting with a dash is a usage error")
    func dashFileName() throws {
        let files = try fixtures()
        #expect(run(["--version", "en.md"], files: files).exitCode == 2)
        #expect(run(["de.md", "--version"], files: files).exitCode == 2)
    }

    @Test("Versions that are not X.Y.Z are rejected, with and without v")
    func invalidVersions() throws {
        for version in ["1.0", "v1.0.0", "01.0.0"] {
            let outcome = run(["de.md", "en.md", "--version", version], files: try fixtures())
            #expect(outcome.exitCode == 2, "version \(version)")
            #expect(outcome.standardError.first == "invalid version \"\(version)\", expected X.Y.Z")
        }
    }

    @Test("An unreadable file is exit 1 and every unreadable file is named")
    func unreadableFiles() throws {
        let both = run(["de.md", "en.md"])
        #expect(both.exitCode == 1)
        #expect(both.standardError == ["de.md: cannot read the file", "en.md: cannot read the file"])
        var onlyGerman = try fixtures()
        onlyGerman["en.md"] = nil
        let one = run(["de.md", "en.md"], files: onlyGerman)
        #expect(one.exitCode == 1)
        #expect(one.standardError == ["en.md: cannot read the file"])
    }

    @Test("Problems are printed as file, line and reason")
    func problemsPrinted() throws {
        var files = try fixtures()
        files["de.md"] = "# T\nfoo\n## 0.1.0\n### Neu\n- a\n"
        let outcome = run(["de.md", "en.md"], files: files)
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError.first == "de.md:2: unexpected line")
    }

    @Test("Problems of both files and the differences come in this order")
    func order() throws {
        var files = try fixtures(english: "unknown_group.en.md")
        files["de.md"] = "# T\nfoo\n## 0.2.0\n### Neu\n- a\n"
        let outcome = run(["de.md", "en.md"], files: files)
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError == [
            "de.md:2: unexpected line",
            #"en.md:5: unknown group "Neu", expected New, Improved or Fixed"#,
            "de.md / en.md: section 0.2.0 exists only in the German file",
            "de.md / en.md: section 0.1.0 exists only in the English file",
        ])
    }

    @Test("A difference in structure is printed with both file names")
    func parityPrinted() throws {
        let outcome = run(["de.md", "en.md"], files: try fixtures(english: "parity_missing_section.en.md"))
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError == ["de.md / en.md: section 0.1.1 exists only in the German file"])
    }

    @Test("A missing release section is printed with the file name only")
    func missingReleaseSectionPrinted() throws {
        let outcome = run(["de.md", "en.md", "--version", "9.9.9"], files: try fixtures())
        #expect(outcome.exitCode == 1)
        #expect(outcome.standardError == ["de.md: no section ## 9.9.9", "en.md: no section ## 9.9.9"])
    }

    @Test("A valid pair is exit 0 and names the newest version")
    func validPair() throws {
        let outcome = run(["de.md", "en.md", "--version", "0.1.1"], files: try fixtures())
        #expect(outcome.exitCode == 0)
        #expect(outcome.standardOutput == ["ok: de.md and en.md hold 3 sections; newest 0.1.2"])
        #expect(outcome.standardError.isEmpty)
    }

    @Test("Without --version a valid pair is exit 0")
    func validPairWithoutVersion() throws {
        let files = [
            "de.md": try ReleaseNotesFixtureFiles.text("valid_single_group.md"),
            "en.md": "# What's New in Gesto\n\n## 0.2.0\n\n### New\n- One item\n",
        ]
        let outcome = run(["de.md", "en.md"], files: files)
        #expect(outcome.exitCode == 0, "\(outcome.standardError)")
        #expect(outcome.standardOutput == ["ok: de.md and en.md hold 1 sections; newest 0.2.0"])
    }
}
