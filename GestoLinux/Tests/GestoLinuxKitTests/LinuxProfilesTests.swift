import Foundation
import GestoCore
import Testing
@testable import GestoLinuxKit

/// The bundled Linux app profiles (issue #170) in `GestoLinux/Resources/profiles`.
@Suite("Linux profiles")
struct LinuxProfilesTests {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Resources/profiles")

    static func files() throws -> [ProfileFile] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        return names.map { ProfileFile(name: $0, data: FileManager.default.contents(atPath: directory.appendingPathComponent($0).path)) }
    }

    static func profiles() throws -> [ActionProfile] {
        try ProfileCatalog.load(files(), global: LinuxActionMap.defaults).catalog.profiles
    }

    /// Every shortcut of a profile, active bindings and templates.
    static func shortcuts(_ profile: ActionProfile) -> [CustomAction] {
        (Array(profile.bindings.actions.values) + Array(profile.templates.actions.values)).compactMap { action in
            if case .custom(let custom) = action { custom } else { nil }
        }
    }

    @Test func allProfilesLoadWithoutErrors() throws {
        let result = ProfileCatalog.load(try Self.files(), global: LinuxActionMap.defaults)
        #expect(result.errors.isEmpty, "\(result.errors)")
        #expect(result.catalog.profiles.count == 8)
    }

    @Test func identifierIsFileStem() throws {
        for profile in try Self.profiles() {
            #expect(profile.source == profile.bundleIdentifier + ".json")
        }
    }

    @Test func noProfileUsesCommand() throws {
        for profile in try Self.profiles() {
            for shortcut in Self.shortcuts(profile) {
                #expect(!shortcut.keys.modifiers.contains(.command), "\(profile.source): \(shortcut.title)")
            }
            for entry in profile.menu ?? [] {
                #expect(!entry.keys.modifiers.contains(.command), "\(profile.source): menu \(entry.title)")
            }
        }
    }

    @Test(arguments: LinuxKeyboardLayout.allCases)
    func everyBindingConvertsOnEveryLayout(layout: LinuxKeyboardLayout) throws {
        for profile in try Self.profiles() {
            let shortcuts = Self.shortcuts(profile)
            #expect(!shortcuts.isEmpty)
            for shortcut in shortcuts {
                #expect(LinuxKeyStroke(shortcut.keys, layout: layout) != nil, "\(profile.source): \(shortcut.title)")
            }
            for entry in profile.menu ?? [] {
                #expect(LinuxKeyStroke(entry.keys, layout: layout) != nil, "\(profile.source): menu \(entry.title)")
            }
        }
    }

    @Test func requiredAppsPresent() throws {
        let identifiers = Set(try Self.profiles().map(\.bundleIdentifier))
        #expect(identifiers.isSuperset(of: ["firefox", "chromium", "code", "org.gnome.nautilus"]))
        // The classes recorded on Zorin OS (issue #169): Brave and the Flatpak of VS Code.
        #expect(identifiers.isSuperset(of: ["brave-browser", "com.microsoft.VSCode"]))
    }

    @Test func chromiumVariantsAreIdentical() throws {
        let profiles = try Self.profiles()
        let chromium = try #require(profiles.first { $0.bundleIdentifier == "chromium" })
        for name in ["chromium-browser", "brave-browser", "google-chrome"] {
            let variant = try #require(profiles.first { $0.bundleIdentifier == name })
            #expect(chromium.bindings == variant.bindings, "\(name)")
            #expect(chromium.templates == variant.templates, "\(name)")
            #expect(chromium.menu == variant.menu, "\(name)")
        }
    }

    /// Firefox (1.7.0) has the Chromium menu with the same titles and icons; only private window and
    /// downloads use Firefox's own keys.
    @Test func firefoxMenuFollowsChromiumWithOwnKeys() throws {
        let profiles = try Self.profiles()
        let chromium = try #require(profiles.first { $0.bundleIdentifier == "chromium" })
        let firefox = try #require(profiles.first { $0.bundleIdentifier == "firefox" })
        let chromiumMenu = try #require(chromium.menu)
        let firefoxMenu = try #require(firefox.menu)
        #expect(firefoxMenu.map(\.title) == chromiumMenu.map(\.title))
        #expect(firefoxMenu.map(\.icon) == chromiumMenu.map(\.icon))
        let differing = zip(firefoxMenu, chromiumMenu).filter { $0.0.keys != $0.1.keys }.map { $0.0.title }
        #expect(differing == ["New Private Window", "Downloads"])
        #expect(firefox.bindings == chromium.bindings)
        #expect(firefox.templates == chromium.templates)
    }

    @Test func vsCodeFlatpakMatchesTheDebProfile() throws {
        let profiles = try Self.profiles()
        let deb = try #require(profiles.first { $0.bundleIdentifier == "code" })
        let flatpak = try #require(profiles.first { $0.bundleIdentifier == "com.microsoft.VSCode" })
        #expect(deb.bindings == flatpak.bindings)
        #expect(deb.menu == flatpak.menu)
    }

    /// Every icon of a shipped menu has a GTK name, so no entry silently loses its icon (issue #322).
    @Test func everyMenuIconMapsToGtk() throws {
        for profile in try Self.profiles() {
            for entry in profile.menu ?? [] {
                let icon = try #require(entry.icon, "\(profile.source): menu \(entry.title) has no icon")
                #expect(LinuxFunctionMenuIcons.gtkIconName(forSymbol: icon) != nil, "\(profile.source): \(icon)")
            }
        }
    }

    /// Every icon of the Linux browser template has a GTK name, so marked browsers show their menu icons (1.7.0).
    @Test func everyBrowserTemplateIconMapsToGtk() throws {
        for entry in BrowserTemplate.linux.menu {
            let icon = try #require(entry.icon, "browser template: \(entry.title) has no icon")
            #expect(LinuxFunctionMenuIcons.gtkIconName(forSymbol: icon) != nil, "browser template: \(icon)")
        }
    }

    /// The recorded Zorin classes select their profile through the catalog (case-insensitive).
    @Test(arguments: [("Brave-browser", "brave-browser"), ("com.microsoft.VSCode", "com.microsoft.VSCode"), ("Firefox", "firefox")])
    func recordedClassesSelectTheirProfile(identifier: String, expected: String) throws {
        let catalog = try ProfileCatalog.load(Self.files(), global: LinuxActionMap.defaults).catalog
        #expect(catalog.profile(forBundleIdentifier: identifier)?.bundleIdentifier == expected)
    }

    /// Chrome and Firefox on Linux (1.7.0) use the titles of the Linux browser template, bindings and menu.
    @Test func linuxBrowserProfilesMatchTheTemplate() throws {
        let profiles = try Self.profiles()
        let template = BrowserTemplate.linux
        for name in ["google-chrome", "firefox"] {
            let profile = try #require(profiles.first { $0.bundleIdentifier == name })
            var titles: [Gesture: String] = [:]
            for (gesture, action) in profile.bindings.actions {
                if case .custom(let custom) = action { titles[gesture] = custom.title }
            }
            var templateTitles: [Gesture: String] = [:]
            for (gesture, action) in template.bindings.actions {
                if case .custom(let custom) = action { templateTitles[gesture] = custom.title }
            }
            #expect(titles == templateTitles, "\(name) bindings")
            // The menu is the Chromium menu with ten entries, not the six of the template.
            let chromium = try #require(profiles.first { $0.bundleIdentifier == "chromium" })
            #expect(profile.menu?.map(\.title) == chromium.menu?.map(\.title), "\(name) menu")
        }
    }
}
