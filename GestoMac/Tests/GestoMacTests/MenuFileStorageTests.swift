import Foundation
import GestoCore
import Testing

@Suite("MenuFileStorage")
struct MenuFileStorageTests {
    /// Creates an empty temporary directory and removes it when `body` ends.
    private func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GestoMenuFileStorageTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory)
    }

    @Test func missingUserFileGivesNil() throws {
        try withTemporaryDirectory { directory in
            let storage = MenuFileStorage(bundledFileURL: nil, userFileURL: directory.appendingPathComponent("menu.json"))
            #expect(storage.loadUserFile() == nil)
        }
    }

    @Test func nilUserFileURLGivesNil() {
        #expect(MenuFileStorage(bundledFileURL: nil, userFileURL: nil).loadUserFile() == nil)
    }

    @Test func existingUserFileIsRead() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("menu.json")
            try Data("{}".utf8).write(to: url)
            let file = MenuFileStorage(bundledFileURL: nil, userFileURL: url).loadUserFile()
            #expect(file == ProfileFile(name: "menu.json", data: Data("{}".utf8)))
        }
    }

    @Test func unreadableUserFileHasNoData() throws {
        try withTemporaryDirectory { directory in
            // A directory named menu.json exists but cannot be read as a file.
            let url = directory.appendingPathComponent("menu.json", isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            let file = MenuFileStorage(bundledFileURL: nil, userFileURL: url).loadUserFile()
            #expect(file == ProfileFile(name: "menu.json", data: nil))
        }
    }

    @Test func loadingTheUserFileNeverCreatesIt() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("Gesto/menu.json")
            _ = MenuFileStorage(bundledFileURL: nil, userFileURL: url).loadUserFile()
            #expect(!FileManager.default.fileExists(atPath: url.path))
            #expect(!FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
        }
    }

    @Test func bundledFileIsRead() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("default.json")
            try Data("[]".utf8).write(to: url)
            let file = MenuFileStorage(bundledFileURL: url, userFileURL: nil).loadBundledFile()
            #expect(file == ProfileFile(name: "default.json", data: Data("[]".utf8)))
        }
    }

    @Test func missingBundledFileStillReturnsAFileWithoutData() {
        #expect(MenuFileStorage(bundledFileURL: nil, userFileURL: nil).loadBundledFile()
            == ProfileFile(name: "default.json", data: nil))
        let missing = URL(fileURLWithPath: "/nonexistent/Gesto/default.json")
        #expect(MenuFileStorage(bundledFileURL: missing, userFileURL: nil).loadBundledFile()
            == ProfileFile(name: "default.json", data: nil))
    }

    @Test func defaultLocationsUseTheExpectedNames() {
        let storage = MenuFileStorage(bundle: Bundle(for: BundleToken.self))
        #expect(storage.userFileURL?.lastPathComponent == "menu.json")
        #expect(storage.userFileURL?.deletingLastPathComponent().lastPathComponent == "Gesto")
    }

    private final class BundleToken {}
}
