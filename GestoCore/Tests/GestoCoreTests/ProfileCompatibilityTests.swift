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

    @Test func formatVersionIsOne() {
        #expect(ProfileDecoder.formatVersion == 1)
    }
}
