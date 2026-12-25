import Foundation
import GestoCore
import Testing

/// Pins the shipped Safari profile (issue #364). A typo in
/// `Profiles/com.apple.Safari.json` would only change a gesture silently, so it must fail here.
@Suite("Safari profile")
struct SafariProfileTests {
    static let bundleIdentifier = "com.apple.Safari"

    private static func loadProfile() throws -> ActionProfile {
        try #require(ShippedProfilesTests.loadCatalog().profile(forBundleIdentifier: bundleIdentifier))
    }

    private static func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers) throws -> CustomAction {
        CustomAction(title: title, keys: try #require(KeyCombination(key: key, modifiers: modifiers)))
    }

    private static func customTab(_ title: String, _ modifiers: ShortcutModifiers) throws -> CustomAction {
        CustomAction(title: title, keys: try #require(KeyCombination(special: .tab, modifiers: modifiers)))
    }

    @Test func shipsUnderBundleIdentifierFileName() throws {
        let profile = try Self.loadProfile()
        #expect(profile.source == "com.apple.Safari.json")
        #expect(profile.bundleIdentifier == Self.bundleIdentifier)
    }

    @Test func activeBindingsAreTheFour() throws {
        let expected = try ActionBindings([
            Gesture(.up, .left): .custom(Self.customTab("Previous Tab", [.shift, .control])),
            Gesture(.up, .right): .custom(Self.customTab("Next Tab", [.control])),
            Gesture(.left, .up): .custom(Self.custom("Reload", "r", [.command])),
            Gesture(.right, .up): .custom(Self.custom("New Tab", "t", [.command])),
        ])
        let profile = try Self.loadProfile()
        #expect(profile.bindings == expected)
        #expect(profile.templates.actions.isEmpty)
    }

    /// ←→ and →← have no profile entry: the global "Tab schließen" and "Tab wieder öffnen" actions apply,
    /// so their switches work in Safari.
    @Test func tabCloseReopenBackAndForwardComeFromGlobals() {
        let bindings = ShippedProfilesTests.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        #expect(bindings.action(for: Gesture(.left, .right)) == .builtIn(.closeTab))
        #expect(bindings.action(for: Gesture(.right, .left)) == .builtIn(.reopenTab))
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(bindings.action(for: Gesture(.right)) == .builtIn(.forward))
    }

    @Test func menuListsTheSixTabActions() throws {
        let menu = try #require(try Self.loadProfile().menu)
        #expect(menu.map(\.title) == ["New Tab", "Close Tab", "Reopen Closed Tab", "Reload", "Previous Tab", "Next Tab"])
    }
}
