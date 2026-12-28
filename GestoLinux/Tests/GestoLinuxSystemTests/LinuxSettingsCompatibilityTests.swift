#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem
import Testing

/// The Linux daemon and settings window read the settings files of every earlier release (issue #271).
/// The bytes come from the frozen fixtures in `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/settings`.
@Suite("Linux settings compatibility")
struct LinuxSettingsCompatibilityTests {
    static let fixtureNames = [
        "settings-v0.0.4.json",
        "settings-v0.0.4-defaults.json",
        "settings-v0.0.8.json",
        "settings-v0.0.9.json",
        "settings-v0.5.0.json",
        "settings-v0.6.0.json",
        "settings-v0.7.0.json",
        "settings-v0.7.0-defaults.json",
        "settings-v1.1.0.json",
        "settings-v1.4.0.json",
        "settings-v1.5.0.json",
        "settings-v1.7.0.json",
        "settings-v1.8.0.json",
    ]

    /// `GestoLinux/Tests/GestoLinuxSystemTests/<file>` → repository root → `GestoCore/…/settings`.
    static var fixtureDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/settings")
    }

    @Test(arguments: fixtureNames)
    func linuxReadsEveryHistoricalSettingsFile(_ name: String) throws {
        let source = Self.fixtureDirectory.appendingPathComponent(name)
        let data = try Data(contentsOf: source)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gesto-settings-compat-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let settingsPath = directory.appendingPathComponent("settings.json")
        try data.write(to: settingsPath)

        let file = LinuxSettingsFile(directory: directory.path)
        let loaded = LinuxSettingsFile.decodeIfValid(file.load())
        #expect(loaded != nil)
        #expect(loaded == GestoSettings.decoded(from: data))
        // A readable file is never renamed to settings.json.invalid.
        #expect(FileManager.default.fileExists(atPath: settingsPath.path))
        #expect(!FileManager.default.fileExists(atPath: settingsPath.path + ".invalid"))
    }

    /// A Linux save keeps the macOS-only trail effects (issue #306): Linux decodes and re-encodes all settings.
    @Test func linuxSaveKeepsTrailEffects() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gesto-settings-effects-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = LinuxSettingsFile(directory: directory.path)
        #expect(file.save(Data(#"{"trailEffects":{"glow":false}}"#.utf8)))
        _ = file.update { $0.setTrailWidth(9) }
        let reloaded = try #require(LinuxSettingsFile.decodeIfValid(file.load()))
        #expect(reloaded.trailEffects == TrailEffects(showsGlow: false))
        #expect(reloaded.trailStyle.width == 9)
    }

    @Test func configDirectoryEndsInGesto() {
        #expect(
            LinuxPaths.configDirectory(environment: ["XDG_CONFIG_HOME": "/home/example/.cfg"])
                == "/home/example/.cfg/gesto"
        )
        #expect(
            LinuxPaths.configDirectory(environment: ["HOME": "/home/example"])
                == "/home/example/.config/gesto"
        )
    }
}
#endif
