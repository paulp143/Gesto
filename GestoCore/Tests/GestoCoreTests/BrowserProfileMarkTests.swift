import Foundation
import Testing
@testable import GestoCore

/// The "Als Browser behandeln" marker of a stored app profile (1.7.0): stored only when set, read leniently.
@Suite("Browser marker of stored profiles")
struct BrowserProfileMarkTests {
    private func settings(with profile: StoredAppProfile) -> GestoSettings {
        var settings = GestoSettings()
        settings.appProfiles = [profile]
        return settings
    }

    private func encodedText(_ settings: GestoSettings) throws -> String {
        String(decoding: try settings.encodedData(), as: UTF8.self)
    }

    @Test("a marked profile is written with browser true")
    func markedIsWritten() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.browser", name: "Example", isBrowser: true))
        let text = try encodedText(settings(with: profile))
        #expect(text.contains("\"browser\":true"))
    }

    @Test("an unmarked profile has no browser key, so earlier versions read the same file")
    func unmarkedHasNoKey() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.editor", name: "Example"))
        let text = try encodedText(settings(with: profile))
        #expect(!text.contains("browser"))
    }

    @Test("the marker survives a write and a read")
    func roundTrip() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.browser", name: "Example", isBrowser: true))
        let decoded = GestoSettings.decoded(from: try settings(with: profile).encodedData())
        #expect(decoded.appProfile(forBundleIdentifier: "org.example.browser")?.isBrowser == true)
    }

    @Test("a value that is not a boolean reads as not a browser")
    func invalidValueIsFalse() throws {
        let json = Data(#"{"appProfiles":[{"bundleIdentifier":"org.example.browser","browser":"yes","name":"Example"}]}"#.utf8)
        let decoded = GestoSettings.decoded(from: json)
        #expect(decoded.appProfile(forBundleIdentifier: "org.example.browser")?.isBrowser == false)
    }

    @Test("a deleted profile is never a browser")
    func deletedIsNeverBrowser() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.browser", name: "Example", isDeleted: true, isBrowser: true))
        #expect(profile.isBrowser == false)
    }
}

/// What the marker does to the catalog and to the gestures the user adds (1.7.0).
@Suite("Browser marker effects")
struct BrowserMarkEffectTests {
    private let template = BrowserTemplate.macOS
    private let identifier = "org.example.browser"

    private func settings(overrides: [Gesture: BindingOverride] = [:], isBrowser: Bool = true) -> GestoSettings {
        var settings = GestoSettings()
        settings.appProfiles = [StoredAppProfile(
            bundleIdentifier: identifier, name: "Example", bindingOverrides: overrides, isBrowser: isBrowser
        )!]
        return settings
    }

    private func catalog(_ settings: GestoSettings, bundled: [BundledProfileBase] = []) -> ProfileCatalog {
        settings.profileCatalog(global: ActionBindings(.globalDefaults), bundled: bundled, browserTemplate: template)
    }

    @Test("a marked profile gets the template's gestures, inactive template and menu")
    func markedGetsTemplate() {
        let profile = catalog(settings()).profile(forBundleIdentifier: identifier)
        #expect(profile?.bindings == template.bindings)
        #expect(profile?.menu == template.menu)
        // The inactive template lives in the base, not in the effective profile.
        let base = settings().ownBrowserBase(forBundleIdentifier: identifier, template: template)
        #expect(base?.templateReferences.isEmpty == false)
    }

    @Test("an own gesture wins over the template")
    func ownGestureWins() {
        let profile = catalog(settings(overrides: [Gesture(.up, .left): .bound(.builtIn(.paste))])).profile(forBundleIdentifier: identifier)
        #expect(profile?.bindings.action(for: Gesture(.up, .left)) == .builtIn(.paste))
        #expect(profile?.bindings.action(for: Gesture(.up, .right)) == template.bindings.action(for: Gesture(.up, .right)))
    }

    @Test("a shipped profile of the same app takes precedence over the mark")
    func shippedWins() {
        let shipped = BundledProfileBase(ActionProfile(
            bundleIdentifier: identifier, source: "shipped.json", bindings: ActionBindings([Gesture(.down): .builtIn(.paste)])
        ))
        let profile = catalog(settings(), bundled: [shipped]).profile(forBundleIdentifier: identifier)
        #expect(profile?.bindings == ActionBindings([Gesture(.down): .builtIn(.paste)]))
    }

    @Test("unmarking frees the gestures for the global ones")
    func unmarkingFreesGestures() {
        var settings = settings()
        let result1 = settings.setAppProfileIsBrowser(false, bundleIdentifier: identifier)
        #expect(result1)
        #expect(catalog(settings).profile(forBundleIdentifier: identifier)?.bindings.action(for: Gesture(.up, .left)) == nil)
    }

    @Test("switching off removes template references and removed gestures, own gestures stay")
    func switchingOffCleansUp() {
        var settings = settings(overrides: [
            Gesture(.up, .left): .bound(.profileShortcut(title: "Previous Tab")),
            Gesture(.up, .right): .removed,
            Gesture(.right, .left): .bound(.builtIn(.paste)),
        ], isBrowser: true)
        let result = settings.setAppProfileIsBrowser(false, bundleIdentifier: identifier)
        #expect(result)
        #expect(settings.appProfile(forBundleIdentifier: identifier)?.bindingOverrides == [Gesture(.right, .left): .bound(.builtIn(.paste))])
    }

    @Test("switching on removes the same references as well")
    func switchingOnCleansUp() {
        var settings = settings(overrides: [
            Gesture(.up, .left): .bound(.profileShortcut(title: "Previous Tab")),
            Gesture(.up, .right): .removed,
            Gesture(.right, .left): .bound(.builtIn(.paste)),
        ], isBrowser: false)
        let result = settings.setAppProfileIsBrowser(true, bundleIdentifier: identifier)
        #expect(result)
        #expect(settings.appProfile(forBundleIdentifier: identifier)?.bindingOverrides == [Gesture(.right, .left): .bound(.builtIn(.paste))])
    }

    @Test("the same value changes nothing and reports success; unknown or deleted profiles refuse")
    func setIsBrowserReports() throws {
        var settings = settings()
        let result4 = settings.setAppProfileIsBrowser(true, bundleIdentifier: identifier)
        #expect(result4)
        let result5 = settings.setAppProfileIsBrowser(true, bundleIdentifier: "org.example.none")
        #expect(result5 == false)
        settings.appProfiles = [try #require(StoredAppProfile(bundleIdentifier: identifier, name: "Example", isDeleted: true))]
        let result6 = settings.setAppProfileIsBrowser(true, bundleIdentifier: identifier)
        #expect(result6 == false)
    }

    @Test("removing the last own gesture keeps the mark")
    func lastGestureKeepsMark() throws {
        var settings = settings(overrides: [Gesture(.right): .bound(.builtIn(.paste))])
        let base = try #require(settings.ownBrowserBase(forBundleIdentifier: identifier, template: template))
        let result7 = settings.setBundledProfileBinding(nil, for: Gesture(.right), base: base)
        #expect(result7)
        #expect(settings.appProfile(forBundleIdentifier: identifier)?.isBrowser == true)
        #expect(settings.appProfile(forBundleIdentifier: identifier)?.bindingOverrides.isEmpty == true)
    }

    @Test("reset, delete and switch-off do nothing to a marked profile")
    func factoryOperationsSkipMarked() throws {
        var settings = settings(overrides: [Gesture(.right): .bound(.builtIn(.paste))])
        let base = try #require(settings.ownBrowserBase(forBundleIdentifier: identifier, template: template))
        settings.resetBundledProfile(base)
        settings.deleteBundledProfile(base)
        settings.setBundledProfileEnabled(false, base: base)
        #expect(settings.appProfile(forBundleIdentifier: identifier)?.isBrowser == true)
        #expect(settings.appProfile(forBundleIdentifier: identifier)?.bindingOverrides.count == 1)
        #expect(settings.isBundledProfileEnabled(base))
    }

    @Test("a stale base after unmarking is refused")
    func staleBaseRefused() throws {
        var settings = settings()
        let base = try #require(settings.ownBrowserBase(forBundleIdentifier: identifier, template: template))
        let result8 = settings.setAppProfileIsBrowser(false, bundleIdentifier: identifier)
        #expect(result8)
        let result9 = settings.setBundledProfileBinding(.builtIn(.paste), for: Gesture(.right), base: base)
        #expect(result9 == false)
        #expect(settings.ownBrowserBase(forBundleIdentifier: identifier, template: template) == nil)
    }

    @Test("the own base is nil without a mark, when deleted or when missing")
    func ownBaseNil() throws {
        #expect(settings(isBrowser: false).ownBrowserBase(forBundleIdentifier: identifier, template: template) == nil)
        #expect(GestoSettings().ownBrowserBase(forBundleIdentifier: identifier, template: template) == nil)
        var deleted = GestoSettings()
        deleted.appProfiles = [try #require(StoredAppProfile(bundleIdentifier: identifier, name: "Example", isDeleted: true))]
        #expect(deleted.ownBrowserBase(forBundleIdentifier: identifier, template: template) == nil)
    }
}
