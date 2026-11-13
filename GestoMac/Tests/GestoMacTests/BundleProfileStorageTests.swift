import Foundation
import GestoCore
import Testing
@testable import Gesto

@Suite("BundleProfileStorage")
struct BundleProfileStorageTests {
    /// Creates an empty temporary directory and removes it again when the closure returns.
    private func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory)
    }

    @Test func returnsJSONFilesSortedByName() throws {
        try withTemporaryDirectory { directory in
            try Data("b".utf8).write(to: directory.appendingPathComponent("b.json"))
            try Data("a".utf8).write(to: directory.appendingPathComponent("a.JSON"))
            try Data("c".utf8).write(to: directory.appendingPathComponent("c.txt"))
            try Data("h".utf8).write(to: directory.appendingPathComponent(".hidden.json"))
            try Data().write(to: directory.appendingPathComponent(".gitkeep"))

            let files = BundleProfileStorage(directory: directory).loadProfileFiles()
            #expect(files.map(\.name) == ["a.JSON", "b.json"])
            #expect(files.first?.data == Data("a".utf8))
        }
    }

    @Test func nilDirectoryReturnsEmpty() {
        #expect(BundleProfileStorage(directory: nil).loadProfileFiles().isEmpty)
    }

    @Test func missingDirectoryReturnsEmpty() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString)")
        #expect(BundleProfileStorage(directory: missing).loadProfileFiles().isEmpty)
    }

    @Test func unreadableEntryHasNilData() throws {
        try withTemporaryDirectory { directory in
            try FileManager.default.createDirectory(at: directory.appendingPathComponent("dir.json"), withIntermediateDirectories: false)
            let files = BundleProfileStorage(directory: directory).loadProfileFiles()
            #expect(files == [ProfileFile(name: "dir.json", data: nil)])
        }
    }
}
