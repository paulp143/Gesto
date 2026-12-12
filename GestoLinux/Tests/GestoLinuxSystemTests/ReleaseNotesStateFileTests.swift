#if os(Linux)
import Foundation
import GestoCore
import Testing
@testable import GestoLinuxSystem

@Suite("Release notes state file (issue #243)")
struct ReleaseNotesStateFileTests {
    private static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-notes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    private func version(_ string: String) throws -> ReleaseVersion {
        try #require(ReleaseVersion(string))
    }

    @Test func missingFileLoadsNothing() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        #expect(ReleaseNotesStateFile(path: directory + "/release-notes-seen").loadLastSeen() == nil)
    }

    @Test func savedVersionIsLoadedAgain() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = ReleaseNotesStateFile(path: directory + "/release-notes-seen")
        let current = try version("0.1.2")
        #expect(file.saveLastSeen(current))
        #expect(file.loadLastSeen() == current)
    }

    @Test func fileIsOwnerOnly() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = ReleaseNotesStateFile(path: directory + "/release-notes-seen")
        #expect(file.saveLastSeen(try version("0.1.2")))
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func missingFolderIsCreatedAndNoTemporaryFileRemains() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let folder = directory + "/config/gesto"
        let file = ReleaseNotesStateFile(path: folder + "/release-notes-seen")
        #expect(file.saveLastSeen(try version("0.1.2")))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder) == ["release-notes-seen"])
    }

    @Test func writingOntoAFolderFailsAndLeavesNoTemporaryFile() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let target = directory + "/release-notes-seen"
        try FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        let current = try version("0.1.2")
        let saved = ReleaseNotesStateFile(path: target).saveLastSeen(current)
        #expect(!saved)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory) == ["release-notes-seen"])
    }

    @Test func invalidTextLoadsNothing() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/release-notes-seen"
        try "Unsinn\n".write(toFile: path, atomically: true, encoding: .utf8)
        #expect(ReleaseNotesStateFile(path: path).loadLastSeen() == nil)
        try "v0.1.0\n".write(toFile: path, atomically: true, encoding: .utf8)
        #expect(ReleaseNotesStateFile(path: path).loadLastSeen() == nil)
    }
}
#endif
