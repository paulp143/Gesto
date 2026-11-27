import Foundation
import GestoCore
import Testing

/// Pins the shipped Brave profile (issue #79). A typo in
/// `Profiles/com.brave.Browser.json` would only change a gesture silently, so it must fail here.
@Suite("Brave profile")
struct BraveProfileTests {
    static let bundleIdentifier = "com.brave.Browser"

    static func loadCatalog() -> ProfileCatalog {
        ShippedProfilesTests.loadCatalog()
    }

    private static func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers) throws -> BoundAction {
        let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
        return .custom(CustomAction(title: title, keys: keys))
    }

    private static func customSpecial(_ title: String, _ key: SpecialKey, _ modifiers: ShortcutModifiers) throws -> BoundAction {
        let keys = try #require(KeyCombination(special: key, modifiers: modifiers))
        return .custom(CustomAction(title: title, keys: keys))
    }

    static func expectedBindings() throws -> ActionBindings {
        try ActionBindings([
            Gesture(.up, .left): customSpecial("Previous Tab", .leftArrow, [.option, .command]),
            Gesture(.up, .right): customSpecial("Next Tab", .rightArrow, [.option, .command]),
            Gesture(.left, .up): custom("Reload", "r", [.command]),
            Gesture(.left, .right): custom("Close Tab", "w", [.command]),
            Gesture(.right, .left): custom("Reopen Closed Tab", "t", [.shift, .command]),
            Gesture(.right, .up): custom("New Tab", "t", [.command]),
        ])
    }

    static func expectedTemplates() throws -> ActionBindings {
        try ActionBindings([
            Gesture(.left, .down): custom("Close All Tabs", "w", [.option, .command]),
            Gesture(.down, .left): customSpecial("Stop Loading", .escape, []),
            Gesture(.right, .down, .left, .up): custom("Brave Settings", ",", [.command]),
        ])
    }

    /// The profile entry for ←→ replaces the global close tab gesture; both send ⌘W.
    @Test func closeTabProfileEntryWinsOverGlobal() throws {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        #expect(bindings.action(for: Gesture(.left, .right)) == (try Self.custom("Close Tab", "w", [.command])))
        #expect(ActionBindings(.globalDefaults).action(for: Gesture(.left, .right)) == .builtIn(.closeTab))
    }

    @Test func shipsUnderBundleIdentifierFileName() {
        let profile = Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier)
        #expect(profile?.source == "com.brave.Browser.json")
        #expect(profile?.bundleIdentifier == Self.bundleIdentifier)
    }

    @Test func activeBindingsAreTheSix() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        #expect(profile.bindings == (try Self.expectedBindings()))
    }

    @Test func templatesAreTheThree() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        #expect(profile.templates == (try Self.expectedTemplates()))
    }

    @Test func noScrollOrSiteMenuGestures() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let excluded = [
            Gesture(.up),
            Gesture(.down),
            Gesture(.up, .down),
            Gesture(.down, .up),
            Gesture(.right, .down),
            Gesture(.down, .right),
            Gesture(.right, .down, .right),
        ]
        for gesture in excluded {
            #expect(profile.bindings.action(for: gesture) == nil, "\(gesture) must not be active")
            #expect(profile.templates.action(for: gesture) == nil, "\(gesture) must not be a template")
        }
    }

    @Test func backAndForwardComeFromGlobals() {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(bindings.action(for: Gesture(.right)) == .builtIn(.forward))
    }

    @Test func templatesFallBackToGlobals() {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        #expect(bindings.action(for: Gesture(.down, .left)) == .builtIn(.newFolder))
        #expect(bindings.action(for: Gesture(.right, .down, .left, .up)) == .builtIn(.openGestoSettings))
        #expect(bindings.action(for: Gesture(.left, .down)) == nil)
    }

    @Test func baseExposesTemplateTitles() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let base = BundledProfileBase(profile)
        #expect(base.shortcutTitles.contains("Close All Tabs"))
        #expect(base.shortcutTitles.contains("Stop Loading"))
        #expect(base.shortcutTitles.contains("Brave Settings"))
    }
}
