import Foundation
import Testing
@testable import GestoCore

/// Tests for the loader of the frozen compatibility files (issue #270).
@Suite("Compatibility fixture files")
struct CompatibilityFixtureFilesTests {
    @Test func directoryExistsAndHasReadme() throws {
        let directory = try CompatibilityFixtureFiles.directory()
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("README.md").path))
    }

    @Test func snapshotLinesDropCommentsAndTrailingBlankLines() {
        #expect(CompatibilityFixtureFiles.snapshotLines("# c\na\n\nb\n\n") == ["a", "", "b"])
    }

    @Test func snapshotSectionReturnsLinesUntilNextHeader() {
        let text = "[x]\na\n[y]\nb"
        #expect(CompatibilityFixtureFiles.snapshotSection("x", in: text) == ["a"])
        #expect(CompatibilityFixtureFiles.snapshotSection("y", in: text) == ["b"])
        #expect(CompatibilityFixtureFiles.snapshotSection("z", in: text) == nil)
    }

    @Test func repositoryRootContainsPackageFolders() {
        let package = CompatibilityFixtureFiles.repositoryRoot.appendingPathComponent("GestoCore/Package.swift")
        #expect(FileManager.default.fileExists(atPath: package.path))
    }
}
