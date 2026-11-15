import Foundation
import GestoCore
import Testing

/// Guards the profiles that ship in the app bundle: a broken file would be skipped at launch
/// with only a log line, so it must fail here first.
@Suite("Shipped profiles")
struct ShippedProfilesTests {
    /// `Profiles/` at the repository root, located from this file (`GestoMac/Tests/GestoMacTests`).
    static var profilesDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Profiles")
    }

    /// Shipped profiles loaded like the app does at launch.
    static func loadCatalog() -> ProfileCatalog {
        let files = BundleProfileStorage(directory: profilesDirectory).loadProfileFiles()
        return ProfileCatalog.load(files, global: .globalDefaults).catalog
    }

    @Test func profilesDirectoryExists() {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: Self.profilesDirectory.path, isDirectory: &isDirectory)
        #expect(exists && isDirectory.boolValue)
    }

    @Test func everyShippedProfileLoadsWithoutErrors() {
        let files = BundleProfileStorage(directory: Self.profilesDirectory).loadProfileFiles()
        let result = ProfileCatalog.load(files, global: .globalDefaults)
        #expect(result.errors.isEmpty, "\(result.errors.map(\.description))")
        #expect(result.catalog.profiles.count == files.count)
    }

    @Test func everyShippedProfileHasUniqueCustomTitles() {
        let catalog = Self.loadCatalog()
        for profile in catalog.profiles {
            var titles: [String] = []
            for (_, action) in profile.bindings.actions {
                if case .custom(let custom) = action {
                    titles.append(custom.title)
                }
            }
            for (_, action) in profile.templates.actions {
                if case .custom(let custom) = action {
                    titles.append(custom.title)
                }
            }
            #expect(Set(titles).count == titles.count, "Duplicate custom action title in \(profile.bundleIdentifier)")
        }
    }

    @Test func bundledProfileBaseReferencesMatchProfileBindingsCount() {
        let catalog = Self.loadCatalog()
        for profile in catalog.profiles {
            let base = BundledProfileBase(profile)
            #expect(base.references.count == profile.bindings.actions.count)
        }
    }
}
