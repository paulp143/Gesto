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
        #expect(ReleaseNotesBundleFile.load(from: nil, language: .german) == nil)
    }

    @Test("A missing file gives no notes")
    func missingFile() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).md")
        #expect(ReleaseNotesBundleFile.load(from: url, language: .german) == nil)
    }

    @Test("A valid file gives its sections")
    func validFile() throws {
        let url = try temporaryFile("# Neuerungen in Gesto\n\n## 0.1.0\n\n### Neu\n- Eins\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let notes = ReleaseNotesBundleFile.load(from: url, language: .german)
        #expect(notes?.sections.map(\.version.description) == ["0.1.0"])
    }

    @Test("A file with problems gives only its valid sections")
    func fileWithProblems() throws {
        let text = "# Neuerungen in Gesto\n\n## 0.2.0\n\n### Neu\n- Gut\n\n## v0.1.0\n\n### Neu\n- Kaputt\n"
        let url = try temporaryFile(text)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let notes = ReleaseNotesBundleFile.load(from: url, language: .german)
        #expect(notes?.sections.map(\.version.description) == ["0.2.0"])
    }

    /// A temporary folder with the given release notes files; the caller removes it.
    private func folder(german: String?, english: String?) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("GestoReleaseNotes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let german {
            try german.write(to: folder.appendingPathComponent("ReleaseNotes.md"), atomically: true, encoding: .utf8)
        }
        if let english {
            try english.write(to: folder.appendingPathComponent("ReleaseNotes.en.md"), atomically: true, encoding: .utf8)
        }
        return folder
    }

    private func urls(in folder: URL) -> (Language) -> URL? {
        { language in
            let url = folder.appendingPathComponent(ReleaseNotesLocalization.fileName(for: language))
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }

    private static let germanText = "# Neuerungen in Gesto\n\n## 0.1.0\n\n### Neu\n- Eins\n"
    private static let englishText = "# What's New in Gesto\n\n## 0.1.0\n\n### New\n- One\n"

    @Test("The notes come in the UI language")
    func chosenLanguage() throws {
        let folder = try folder(german: Self.germanText, english: Self.englishText)
        defer { try? FileManager.default.removeItem(at: folder) }
        let english = ReleaseNotesBundleFile.load(language: .english, url: urls(in: folder))
        let german = ReleaseNotesBundleFile.load(language: .german, url: urls(in: folder))
        #expect(english?.sections.first?.groups.first?.items == ["One"])
        #expect(german?.sections.first?.groups.first?.items == ["Eins"])
    }

    @Test("A missing English file falls back to the German notes")
    func missingEnglishFile() throws {
        let folder = try folder(german: Self.germanText, english: nil)
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = ReleaseNotesBundleFile.load(language: .english, url: urls(in: folder))
        #expect(notes?.sections.first?.groups.first?.items == ["Eins"])
    }

    @Test("An English file without a valid section falls back to the German notes")
    func brokenEnglishFile() throws {
        let folder = try folder(german: Self.germanText, english: "# What's New in Gesto\n")
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = ReleaseNotesBundleFile.load(language: .english, url: urls(in: folder))
        #expect(notes?.sections.first?.groups.first?.items == ["Eins"])
    }

    @Test("Neither file gives no notes")
    func noFiles() throws {
        let folder = try folder(german: nil, english: nil)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(ReleaseNotesBundleFile.load(language: .english, url: urls(in: folder)) == nil)
    }

    @Test("English notes are read with English headings")
    func englishHeadings() throws {
        let url = try temporaryFile(Self.englishText)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(ReleaseNotesBundleFile.load(from: url, language: .english)?.sections.count == 1)
        #expect(ReleaseNotesBundleFile.load(from: url, language: .german)?.sections.isEmpty == true)
    }
}
