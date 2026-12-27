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

    /// Mail, Finder, VS Code, Brave (issue #323), Safari (issue #364), Chrome and Firefox (1.7.0) ship a function menu.
    @Test func mailFinderVSCodeBraveSafariHaveMenus() {
        let catalog = Self.loadCatalog()
        for bundleIdentifier in ["com.apple.mail", "com.apple.finder", "com.microsoft.VSCode", "com.brave.Browser", "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"] {
            let profile = catalog.profile(forBundleIdentifier: bundleIdentifier)
            #expect((profile?.menu?.isEmpty == false), "\(bundleIdentifier) has no menu")
        }
    }

    /// Each icon is an SF Symbol on this Mac; an unknown name would silently show no icon (issue #321).
    @Test func everyMenuIconIsAnSFSymbol() throws {
        let catalog = Self.loadCatalog()
        for bundleIdentifier in ["com.apple.mail", "com.apple.finder", "com.microsoft.VSCode", "com.brave.Browser", "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"] {
            for entry in catalog.profile(forBundleIdentifier: bundleIdentifier)?.menu ?? [] {
                let icon = try #require(entry.icon, "\(bundleIdentifier) \(entry.title) has no icon")
                #expect(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil, "\(icon) is not an SF Symbol")
            }
        }
    }

    /// Gesture → title of the active custom bindings, ignoring keys.
    private static func titles(_ bindings: ActionBindings) -> [Gesture: String] {
        var result: [Gesture: String] = [:]
        for (gesture, action) in bindings.actions {
            if case .custom(let custom) = action {
                result[gesture] = custom.title
            }
        }
        return result
    }

    /// Chrome and Firefox (1.7.0) are complete files: gestures, titles and the inactive template must match
    /// the browser template, and the menu must match Brave's, so a change to them cannot drift unnoticed.
    @Test func chromeAndFirefoxMatchTheBrowserTemplate() throws {
        let catalog = Self.loadCatalog()
        let template = BrowserTemplate.macOS
        for bundleIdentifier in ["com.google.Chrome", "org.mozilla.firefox"] {
            let profile = try #require(catalog.profile(forBundleIdentifier: bundleIdentifier))
            #expect(Self.titles(profile.bindings) == Self.titles(template.bindings), "\(bundleIdentifier) bindings")
            #expect(Self.titles(profile.templates) == Self.titles(template.templates), "\(bundleIdentifier) templates")
            // The function menu copies Brave's ten entries (titles and icons); only the keys differ per browser.
            let brave = try #require(catalog.profile(forBundleIdentifier: "com.brave.Browser"))
            #expect(profile.menu?.map(\.title) == brave.menu?.map(\.title), "\(bundleIdentifier) menu titles")
            #expect(profile.menu?.map(\.icon) == brave.menu?.map(\.icon), "\(bundleIdentifier) menu icons")
        }
    }

    /// Exactly the shipped browsers have the browser tab gestures; the template recognizes the same set.
    @Test func previousTabGestureBelongsExactlyToTheBrowsers() {
        let catalog = Self.loadCatalog()
        let withPreviousTab = catalog.profiles.filter { profile in
            profile.bindings.actions.values.contains { action in
                if case .custom(let custom) = action { return custom.title == "Previous Tab" }
                return false
            }
        }.map { $0.bundleIdentifier.lowercased() }
        #expect(Set(withPreviousTab) == ["com.apple.safari", "com.brave.browser", "com.google.chrome", "org.mozilla.firefox"])
        for bundleIdentifier in withPreviousTab {
            #expect(BrowserTemplate.macOS.isBundledBrowser(bundleIdentifier), "\(bundleIdentifier) is not a template browser")
        }
    }
}
