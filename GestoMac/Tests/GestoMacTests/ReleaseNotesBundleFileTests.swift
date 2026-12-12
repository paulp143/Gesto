import Foundation
import GestoCore
import Testing

@Suite("Bundled release notes file (issue #242)")
struct ReleaseNotesBundleFileTests {
    /// Writes `text` to a new temporary folder and returns the file URL; the caller removes the folder.
    private func temporaryFile(_ text: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("GestoReleaseNotes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("ReleaseNotes.md")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test("No URL gives no notes")
    func noURL() {
        #expect(ReleaseNotesBundleFile.load(from: nil) == nil)
    }

    @Test("A missing file gives no notes")
    func missingFile() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).md")
        #expect(ReleaseNotesBundleFile.load(from: url) == nil)
    }

    @Test("A valid file gives its sections")
    func validFile() throws {
        let url = try temporaryFile("# Neuerungen in Gesto\n\n## 0.1.0\n\n### Neu\n- Eins\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let notes = ReleaseNotesBundleFile.load(from: url)
        #expect(notes?.sections.map(\.version.description) == ["0.1.0"])
    }

    @Test("A file with problems gives only its valid sections")
    func fileWithProblems() throws {
        let text = "# Neuerungen in Gesto\n\n## 0.2.0\n\n### Neu\n- Gut\n\n## v0.1.0\n\n### Neu\n- Kaputt\n"
        let url = try temporaryFile(text)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let notes = ReleaseNotesBundleFile.load(from: url)
        #expect(notes?.sections.map(\.version.description) == ["0.2.0"])
    }
}
