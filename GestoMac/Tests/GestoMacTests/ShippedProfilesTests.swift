import AppKit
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

    /// Every menu entry of every shipped profile loads without a menu error (issue #323).
    @Test func everyMenuEntryLoadsWithoutErrors() {
        let files = BundleProfileStorage(directory: Self.profilesDirectory).loadProfileFiles()
        let errors = files.flatMap { ProfileDecoder.decode($0.data ?? Data(), source: $0.name).errors }
        #expect(errors.isEmpty, "\(errors)")
    }

    /// Mail, Finder, VS Code, Brave (issue #323) and Safari (issue #364) ship a function menu.
    @Test func mailFinderVSCodeBraveSafariHaveMenus() {
        let catalog = Self.loadCatalog()
        for bundleIdentifier in ["com.apple.mail", "com.apple.finder", "com.microsoft.VSCode", "com.brave.Browser", "com.apple.Safari"] {
            let profile = catalog.profile(forBundleIdentifier: bundleIdentifier)
            #expect((profile?.menu?.isEmpty == false), "\(bundleIdentifier) has no menu")
        }
    }

    /// Each icon is an SF Symbol on this Mac; an unknown name would silently show no icon (issue #321).
    @Test func everyMenuIconIsAnSFSymbol() throws {
        let catalog = Self.loadCatalog()
        for bundleIdentifier in ["com.apple.mail", "com.apple.finder", "com.microsoft.VSCode", "com.brave.Browser", "com.apple.Safari"] {
            for entry in catalog.profile(forBundleIdentifier: bundleIdentifier)?.menu ?? [] {
                let icon = try #require(entry.icon, "\(bundleIdentifier) \(entry.title) has no icon")
                #expect(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil, "\(icon) is not an SF Symbol")
            }
        }
    }
}
