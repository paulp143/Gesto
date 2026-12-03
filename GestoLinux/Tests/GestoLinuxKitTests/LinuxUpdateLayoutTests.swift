import Testing
@testable import GestoLinuxKit

@Suite("LinuxUpdateLayout")
struct LinuxUpdateLayoutTests {
    private let top = "gesto-1.2.3"

    private func release() -> [UstarEntry] {
        [UstarTestBlocks.entry(top, .directory, size: 0)]
            + LinuxUpdateLayout.requiredFiles.map { UstarTestBlocks.entry("\(top)/\($0)") }
    }

    @Test("the top folder carries the version")
    func topFolder() {
        #expect(LinuxUpdateLayout.topFolderName(version: "1.2.3") == "gesto-1.2.3")
    }

    @Test("the release layout is accepted")
    func theReleaseLayoutIsAccepted() {
        #expect(LinuxUpdateLayout.validate(release(), version: "1.2.3"))
    }

    @Test("absolute, dot-dot, empty and outside paths are rejected")
    func absoluteDotDotEmptyAndOutsidePathsAreRejected() {
        for bad in ["/etc/passwd", "gesto-1.2.3/../x", "gesto-1.2.3//x", "gesto-1.2.3/./x", "other/x", "gesto-1.2.3x/y", "", "gesto-1.2.3/a b", "gesto-1.2.3/ä"] {
            #expect(!LinuxUpdateLayout.validate(release() + [UstarTestBlocks.entry(bad)], version: "1.2.3"), "\(bad)")
        }
        #expect(!LinuxUpdateLayout.validate(release(), version: "1.2.4"))
        #expect(LinuxUpdateLayout.isSafeRelativePath("gesto-1.2.3/bin/gesto"))
        #expect(!LinuxUpdateLayout.isSafeRelativePath("a/../b"))
    }

    @Test("duplicate paths are rejected")
    func duplicatePathsAreRejected() {
        #expect(!LinuxUpdateLayout.validate(release() + [UstarTestBlocks.entry("\(top)/bin/gesto")], version: "1.2.3"))
    }

    @Test("each required file is required, and as a regular file")
    func eachRequiredFileIsRequired() {
        for missing in LinuxUpdateLayout.requiredFiles {
            let entries = release().filter { $0.path != "\(top)/\(missing)" }
            #expect(!LinuxUpdateLayout.validate(entries, version: "1.2.3"), "\(missing)")
            let asDirectory = entries + [UstarTestBlocks.entry("\(top)/\(missing)", .directory, size: 0)]
            #expect(!LinuxUpdateLayout.validate(asDirectory, version: "1.2.3"), "\(missing) as directory")
        }
    }

    @Test("the limits are enforced")
    func limitsAreEnforced() {
        let many = (0..<LinuxUpdateLayout.maximumEntries).map { UstarTestBlocks.entry("\(top)/share/f\($0)") }
        #expect(!LinuxUpdateLayout.validate(release() + many, version: "1.2.3"))
        let big = UstarTestBlocks.entry("\(top)/share/big", size: LinuxUpdateLayout.maximumFileBytes + 1)
        #expect(!LinuxUpdateLayout.validate(release() + [big], version: "1.2.3"))
        let max = LinuxUpdateLayout.maximumFileBytes
        let sum = [0, 1, 2].map { UstarTestBlocks.entry("\(top)/share/b\($0)", size: max) }
        #expect(!LinuxUpdateLayout.validate(release() + sum, version: "1.2.3"))
        #expect(LinuxUpdateLayout.validate(release() + [UstarTestBlocks.entry("\(top)/share/b", size: max)], version: "1.2.3"))
    }

    @Test("extra files under share are allowed")
    func extraFilesUnderShareAreAllowed() {
        let extra = [UstarTestBlocks.entry("\(top)/share/gesto/profiles/a.json"), UstarTestBlocks.entry("\(top)/README.md")]
        #expect(LinuxUpdateLayout.validate(release() + extra, version: "1.2.3"))
    }

    @Test("the executables are part of the required files")
    func executablesAreRequired() {
        #expect(LinuxUpdateLayout.executables.isSubset(of: Set(LinuxUpdateLayout.requiredFiles)))
    }
}
