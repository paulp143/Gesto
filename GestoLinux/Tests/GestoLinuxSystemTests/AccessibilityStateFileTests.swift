#if os(Linux)
import Foundation
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

@Suite("Accessibility state file (issue #336)")
struct AccessibilityStateFileTests {
    private static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-a11y-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    @Test func theFileLivesInTheConfigFolder() {
        #expect(
            LinuxPaths.accessibilityStateFile(environment: ["XDG_CONFIG_HOME": "/home/example/.cfg"])
                == "/home/example/.cfg/gesto/accessibility-enabled-by-gesto"
        )
        #expect(
            LinuxPaths.accessibilityStateFile(environment: ["HOME": "/home/example"])
                == "/home/example/.config/gesto/accessibility-enabled-by-gesto"
        )
        #expect(LinuxPaths.accessibilityStateFile(environment: [:]) == nil)
    }

    @Test func createMakesTheFolderAndTheFileForTheOwnerOnly() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = AccessibilityStateFile(path: directory + "/gesto/accessibility-enabled-by-gesto")
        #expect(!file.exists)
        #expect(file.create())
        #expect(file.exists)
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        // Idempotent.
        #expect(file.create())
    }

    @Test func removeDeletesItAndAMissingFileIsFine() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = AccessibilityStateFile(path: directory + "/accessibility-enabled-by-gesto")
        #expect(file.remove())
        #expect(file.create())
        #expect(file.remove())
        #expect(!file.exists)
    }

    @Test func aFolderInTheWayIsNotAFile() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory + "/in-the-way", withIntermediateDirectories: false)
        let file = AccessibilityStateFile(path: directory + "/in-the-way")
        #expect(!file.exists)
        #expect(!file.create())
    }

    @Test func aLinkIsNeverFollowed() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let target = directory + "/target"
        try #require(FileManager.default.createFile(atPath: target, contents: Data("x".utf8)))
        try FileManager.default.createSymbolicLink(atPath: directory + "/link", withDestinationPath: target)
        let file = AccessibilityStateFile(path: directory + "/link")
        #expect(!file.exists)
        #expect(!file.create())
        #expect(FileManager.default.contents(atPath: target) == Data("x".utf8))
    }
}
#endif
