import Foundation
import Testing
@testable import GestoCore

@Suite("Browser template")
struct BrowserTemplateTests {
    private func titles(_ bindings: ActionBindings) -> [Gesture: String] {
        var result: [Gesture: String] = [:]
        for (gesture, action) in bindings.actions {
            if case .custom(let custom) = action {
                result[gesture] = custom.title
            }
        }
        return result
    }

    @Test("macOS template has the four tab, reload and new-tab gestures")
    func macOSBindings() {
        let expected: [Gesture: String] = [
            Gesture(.up, .left): "Previous Tab",
            Gesture(.up, .right): "Next Tab",
            Gesture(.left, .up): "Reload",
            Gesture(.right, .up): "New Tab",
        ]
        #expect(titles(BrowserTemplate.macOS.bindings) == expected)
    }

    @Test("Linux template has the same four gestures")
    func linuxBindings() {
        #expect(titles(BrowserTemplate.linux.bindings) == titles(BrowserTemplate.macOS.bindings))
    }

    @Test("Stop Loading is an inactive template on both platforms")
    func stopLoadingIsTemplate() {
        for template in [BrowserTemplate.macOS, BrowserTemplate.linux] {
            #expect(titles(template.templates) == [Gesture(.down, .left): "Stop Loading"])
            #expect(template.bindings.action(for: Gesture(.down, .left)) == nil)
        }
    }

    @Test("Function menu has the six Safari-style entries on both platforms")
    func menuTitles() {
        let expected = ["New Tab", "Close Tab", "Reopen Closed Tab", "Reload", "Previous Tab", "Next Tab"]
        #expect(BrowserTemplate.macOS.menu.map(\.title) == expected)
        #expect(BrowserTemplate.linux.menu.map(\.title) == expected)
    }

    @Test("Known browsers on macOS, ignoring case")
    func macOSBrowserIdentifiers() {
        let template = BrowserTemplate.macOS
        #expect(template.isBundledBrowser("com.apple.Safari"))
        #expect(template.isBundledBrowser("com.brave.Browser"))
        #expect(template.isBundledBrowser("com.google.Chrome"))
        #expect(template.isBundledBrowser("ORG.MOZILLA.FIREFOX"))
        #expect(template.isBundledBrowser("org.mozilla.firefox"))
        #expect(template.isBundledBrowser("com.microsoft.VSCode") == false)
        #expect(template.isBundledBrowser("chromium") == false)
    }

    @Test("Known browsers on Linux, ignoring case")
    func linuxBrowserIdentifiers() {
        let template = BrowserTemplate.linux
        #expect(template.isBundledBrowser("brave-browser"))
        #expect(template.isBundledBrowser("Chromium"))
        #expect(template.isBundledBrowser("chromium-browser"))
        #expect(template.isBundledBrowser("firefox"))
        #expect(template.isBundledBrowser("google-chrome"))
        #expect(template.isBundledBrowser("Google-Chrome"))
        #expect(template.isBundledBrowser("com.apple.Safari") == false)
    }
}

@Suite("Bundled profile changes")
struct BundledProfileChangesTests {
    private func chromeBase() -> BundledProfileBase {
        BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.google.Chrome",
            source: "com.google.Chrome.json",
            bindings: BrowserTemplate.macOS.bindings,
            templates: BrowserTemplate.macOS.templates,
            menu: BrowserTemplate.macOS.menu
        ))
    }

    private func settingsWith(_ profile: StoredAppProfile) -> GestoSettings {
        var settings = GestoSettings()
        settings.appProfiles.append(profile)
        return settings
    }

    @Test("A stored profile without overrides, switched off or deleted is not a change of nothing")
    func emptyStoredProfileIsNoChange() throws {
        let empty = try #require(StoredAppProfile(
            bundleIdentifier: "com.google.Chrome", name: "Chrome", bindingOverrides: [:], isEnabled: true
        ))
        #expect(settingsWith(empty).bundledProfileHasChanges(chromeBase()) == false)
    }

    @Test("Switched off counts as a change")
    func disabledIsChange() throws {
        let off = try #require(StoredAppProfile(
            bundleIdentifier: "com.google.Chrome", name: "Chrome", bindingOverrides: [:], isEnabled: false
        ))
        #expect(settingsWith(off).bundledProfileHasChanges(chromeBase()) == true)
    }

    @Test("Deleted counts as a change")
    func deletedIsChange() throws {
        let deleted = try #require(StoredAppProfile(
            bundleIdentifier: "com.google.Chrome", name: "Chrome", isDeleted: true
        ))
        #expect(settingsWith(deleted).bundledProfileHasChanges(chromeBase()) == true)
    }

    @Test("An override counts as a change")
    func overrideIsChange() throws {
        let overridden = try #require(StoredAppProfile(
            bundleIdentifier: "com.google.Chrome",
            name: "Chrome",
            bindingOverrides: [Gesture(.right): .bound(.builtIn(.undo))],
            isEnabled: true
        ))
        #expect(settingsWith(overridden).bundledProfileHasChanges(chromeBase()) == true)
    }
}

/// A Chrome profile the user created before 1.7.0 keeps its own gestures when the shipped Chrome profile arrives.
@Suite("Chrome profile created before the update")
struct ChromeProfileBeforeUpdateTests {
    @Test("own gestures win over the shipped Chrome gestures, free ones are filled by the shipped profile")
    func ownGesturesWin() throws {
        var settings = GestoSettings()
        settings.appProfiles = [try #require(StoredAppProfile(
            bundleIdentifier: "com.google.Chrome",
            name: "Chrome",
            bindingOverrides: [Gesture(.up, .left): .bound(.builtIn(.paste))]
        ))]
        let shipped = BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.google.Chrome",
            source: "com.google.Chrome.json",
            bindings: BrowserTemplate.macOS.bindings,
            templates: BrowserTemplate.macOS.templates,
            menu: BrowserTemplate.macOS.menu
        ))
        #expect(settings.bundledProfileReference(for: Gesture(.up, .left), base: shipped) == .builtIn(.paste))
        #expect(settings.bundledProfileReference(for: Gesture(.up, .right), base: shipped) == .profileShortcut(title: "Next Tab"))
        #expect(settings.bundledProfileHasChanges(shipped))
    }
}
