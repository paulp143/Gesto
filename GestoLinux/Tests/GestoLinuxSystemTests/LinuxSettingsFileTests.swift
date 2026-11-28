#if os(Linux)
import Foundation
import Glibc
import GestoCore
import Testing
@testable import GestoLinuxSystem

@MainActor
@Suite("Linux settings file")
struct LinuxSettingsFileTests {
    private static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    @Test func atomicWriteLeavesNoTempFile() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = LinuxSettingsFile(directory: directory + "/gesto")
        #expect(file.save(try GestoSettings.default.encodedData()))
        let names = try FileManager.default.contentsOfDirectory(atPath: file.directory).sorted()
        #expect(names == ["settings.json", "settings.lock"])
    }

    @Test func saveCreatesMissingParentDirectories() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = LinuxSettingsFile(directory: directory + "/config/gesto")
        #expect(file.save(Data("{}".utf8)))
        #expect(file.load() == Data("{}".utf8))
    }

    @Test func fileModeIs0600() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = LinuxSettingsFile(directory: directory)
        #expect(file.save(Data("{}".utf8)))
        var info = stat()
        #expect(stat(file.path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o600)
    }

    @Test func updateIsReadModifyWrite() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = LinuxSettingsFile(directory: directory)
        _ = file.update { $0.gesturesEnabled = false }
        let result = try #require(file.update { $0.setHelpBarDuration(seconds: 9) })
        #expect(result.gesturesEnabled == false)
        #expect(result.helpBarDurationSeconds == 9)
        #expect(LinuxSettingsFile.decodeIfValid(file.load()) == result)
    }

    @Test func garbageGivesNil() {
        #expect(LinuxSettingsFile.decodeIfValid(nil) == nil)
        #expect(LinuxSettingsFile.decodeIfValid(Data("not json".utf8)) == nil)
        #expect(LinuxSettingsFile.decodeIfValid(Data("[1]".utf8)) == nil)
        #expect(LinuxSettingsFile.decodeIfValid(Data("{}".utf8)) == .default)
    }

    @Test func externalWriteFiresOnChange() async throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = LinuxSettingsFile(directory: directory)
        var changes: [GestoSettings] = []
        let sync = SettingsSync(file: file, log: { _ in }) { changes.append($0) }
        sync.start()
        defer { sync.stop() }
        _ = LinuxSettingsFile(directory: directory).update { $0.gesturesEnabled = false }
        #expect(await eventually { changes.count == 1 })
        #expect(sync.settings.gesturesEnabled == false)
    }

    @Test func selfWriteDoesNotFireOnChangeTwice() async throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var changes = 0
        let sync = SettingsSync(file: LinuxSettingsFile(directory: directory), log: { _ in }) { _ in changes += 1 }
        sync.start()
        defer { sync.stop() }
        sync.update { $0.gesturesEnabled = false }
        #expect(changes == 1)
        // Give the inotify echo time to arrive; it must compare equal and stay silent.
        _ = await eventually(timeoutMilliseconds: 300) { false }
        #expect(changes == 1)
    }

    @Test func invalidDataIgnoredOnReload() async throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = LinuxSettingsFile(directory: directory)
        _ = file.update { $0.gesturesEnabled = false }
        var changes = 0
        var logged: [String] = []
        let sync = SettingsSync(file: file, log: { message in Task { @MainActor in logged.append(message) } }) { _ in changes += 1 }
        sync.start()
        defer { sync.stop() }
        #expect(file.save(Data("garbage".utf8)))
        #expect(await eventually { !logged.isEmpty })
        #expect(changes == 0)
        #expect(sync.settings.gesturesEnabled == false)
    }

    @Test func userDirectoryBeforeBundled() throws {
        let base = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: base) }
        let user = base + "/user"
        let bundled = base + "/bundled"
        try FileManager.default.createDirectory(atPath: user, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: bundled, withIntermediateDirectories: true)
        for (directory, name) in [(bundled, "b.json"), (bundled, "a.json"), (user, "z.json"), (user, "notes.txt")] {
            try Data("{}".utf8).write(to: URL(fileURLWithPath: directory + "/" + name))
        }
        let names = DirectoryProfileStorage(directories: [user, bundled]).loadProfileFiles().map(\.name)
        #expect(names == ["z.json", "a.json", "b.json"])
    }

    @Test func missingDirectoryIsEmpty() {
        #expect(DirectoryProfileStorage(directories: ["/nonexistent-gesto"]).loadProfileFiles().isEmpty)
    }

    @Test func autostartToggle() throws {
        let base = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: base) }
        let autostart = AutostartFile(path: base + "/autostart/gesto.desktop", executablePath: "/opt/gesto/bin/gesto")
        #expect(!autostart.isEnabled)
        #expect(autostart.setEnabled(true))
        #expect(autostart.isEnabled)
        #expect(autostart.setEnabled(false))
        #expect(!autostart.isEnabled)
        #expect(!FileManager.default.fileExists(atPath: autostart.path))
    }

    @Test func foreignAutostartFileNotDeleted() throws {
        let base = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: base) }
        let path = base + "/gesto.desktop"
        try Data("[Desktop Entry]\nExec=/usr/bin/other\n".utf8).write(to: URL(fileURLWithPath: path))
        let autostart = AutostartFile(path: path, executablePath: "/opt/gesto/bin/gesto")
        #expect(!autostart.setEnabled(false))
        #expect(FileManager.default.fileExists(atPath: path))
    }
}
#endif
