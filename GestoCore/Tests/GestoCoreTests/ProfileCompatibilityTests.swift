import Foundation
import Testing
@testable import GestoCore

/// Historical profile files from earlier releases must keep decoding and loading (issue #270).
@Suite("Profile compatibility")
struct ProfileCompatibilityTests {
    /// Frozen directories below `CompatibilityFixtures/`, one per release that shipped a profile shape.
    static let versionDirectories = [
        "profiles/v0.0.4/macos",
        "profiles/v0.0.4/linux",
        "profiles/v0.0.4/user",
        "profiles/v0.5.0/macos",
        "profiles/v1.3.0/macos",
        "profiles/v1.3.0/linux",
    ]

    /// Number of entries in the `bindings` array of a profile file.
    static func entryCount(_ data: Data) throws -> Int {
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (object?["bindings"] as? [Any])?.count ?? -1
    }

    @Test(arguments: versionDirectories)
    func everyHistoricalProfileDecodesWithoutErrors(_ directory: String) throws {
        let files = try CompatibilityFixtureFiles.profileFiles(in: directory)
        #expect(!files.isEmpty)
        for file in files {
            let data = try #require(file.data, "unreadable \(file.name)")
            let result = ProfileDecoder.decode(data, source: file.name)
            #expect(result.errors.isEmpty, "\(file.name): \(result.errors)")
            let profile = try #require(result.profile, "\(file.name) rejected")
            let accepted = profile.bindings.actions.count + profile.templates.actions.count
            let written = try Self.entryCount(data)
            #expect(accepted == written, "\(file.name): some entries were dropped")
        }
    }

    @Test(arguments: versionDirectories)
    func catalogFindsEveryProfileCaseInsensitively(_ directory: String) throws {
        let files = try CompatibilityFixtureFiles.profileFiles(in: directory)
        let loaded = ProfileCatalog.load(files, global: .globalDefaults)
        #expect(loaded.errors.isEmpty, "\(loaded.errors)")
        for profile in loaded.catalog.profiles {
            let found = loaded.catalog.profile(forBundleIdentifier: profile.bundleIdentifier.uppercased())
            #expect(found?.bundleIdentifier == profile.bundleIdentifier, "\(profile.source) not found in upper case")
        }
        #expect(loaded.catalog.profiles.count == files.count)
    }

    /// Frozen interpretation: every historical entry keeps its gesture, action or shortcut, and its keys.
    @Test(arguments: versionDirectories)
    func everyHistoricalProfileKeepsItsMeaning(_ directory: String) throws {
        let expected = try CompatibilityFixtureFiles.text("profiles/expected.snapshot")
        for file in try CompatibilityFixtureFiles.profileFiles(in: directory) {
            let path = "\(directory)/\(file.name)"
            let section = try #require(CompatibilityFixtureFiles.snapshotSection(path, in: expected), "no section [\(path)]")
            let result = ProfileDecoder.decode(try #require(file.data), source: file.name)
            let actual = BindingsSnapshot.lines(for: try #require(result.profile))
            #expect(actual == section, Comment(rawValue: "\n[\(path)]\n" + actual.joined(separator: "\n")))
        }
    }

    @Test func snapshotCoversEveryFixture() throws {
        let expected = try CompatibilityFixtureFiles.text("profiles/expected.snapshot")
        let sections = expected.split(separator: "\n").filter { $0.hasPrefix("[") }
        #expect(sections.count == 14)
    }

    @Test func formatVersionIsOne() {
        #expect(ProfileDecoder.formatVersion == 1)
    }
}
