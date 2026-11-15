import Carbon.HIToolbox
import CoreGraphics
import Foundation
import GestoCore
import Testing

/// Pins the shipped Finder profile (issues #16–#20). A typo in
/// `Profiles/com.apple.finder.json` would only change a gesture silently, so it must fail here.
@Suite("Finder profile")
struct FinderProfileTests {
    static let bundleIdentifier = "com.apple.finder"

    static func loadCatalog() -> ProfileCatalog {
        ShippedProfilesTests.loadCatalog()
    }

    private static func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers) throws -> BoundAction {
        let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
        return .custom(CustomAction(title: title, keys: keys))
    }

    /// The three Finder gestures exactly as documented in README.md (App profiles > Finder).
    static func expectedBindings() throws -> ActionBindings {
        try ActionBindings([
            Gesture(.down, .up): custom("Get Info", "i", [.command]),
            Gesture(.left, .down): custom("Copy", "c", [.command]),
            Gesture(.right, .down): custom("Move Item Here", "v", [.option, .command]),
        ])
    }

    @Test func profileShipsUnderItsBundleIdentifierFileName() {
        let profile = Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier)
        #expect(profile?.source == "com.apple.finder.json")
        #expect(profile?.bundleIdentifier == Self.bundleIdentifier)
    }

    @Test func profileBindsExactlyTheDocumentedGestures() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let expected = try Self.expectedBindings()
        #expect(profile.bindings == expected)
    }

    /// Issue #18: the previous folder is the global ← (⌘[ / ⌘Ö), so the profile must not bind ←
    /// or reuse a built-in action.
    @Test func profileDoesNotOverrideBack() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        #expect(profile.bindings.action(for: Gesture(.left)) == nil)
        for (gesture, action) in profile.bindings.actions {
            if case .builtIn = action {
                Issue.record("\(gesture) is bound to a built-in action")
            }
        }
    }

    /// The next folder is the global → (⌘] / ⌘Ä); the profile must not bind →.
    @Test func profileDoesNotOverrideForward() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        #expect(profile.bindings.action(for: Gesture(.right)) == nil)
    }

    @Test func overlayKeepsAllGlobalGestures() throws {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        let expected = try Self.expectedBindings()
        #expect(bindings == ActionBindings(.globalDefaults).overlaid(with: expected))
        #expect(bindings.actions.count == ActionBindings(.globalDefaults).actions.count + 2)
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(bindings.action(for: Gesture(.right)) == .builtIn(.forward))
        #expect(bindings.action(for: Gesture(.up, .left)) == .builtIn(.undo))
        #expect(bindings.action(for: Gesture(.up, .right)) == .builtIn(.redo))
        #expect(bindings.action(for: Gesture(.down, .right)) == .builtIn(.closeWindow))
        #expect(bindings.action(for: Gesture(.up, .down)) == .builtIn(.openSettings))
        #expect(bindings.action(for: Gesture(.down)) == .builtIn(.openAppMenu))
        for (gesture, action) in expected.actions {
            #expect(bindings.action(for: gesture) == action, "\(gesture)")
        }
    }

    @Test func otherAppsKeepTheirBindings() throws {
        let catalog = Self.loadCatalog()
        #expect(catalog.bindings(forBundleIdentifier: "com.apple.TextEdit") == ActionBindings(.globalDefaults))
        #expect(catalog.bindings(forBundleIdentifier: "com.cocoatech.PathFinder") == ActionBindings(.globalDefaults))
        let vsCodeProfile = try VSCodeProfileTests.expectedBindings()
        let vsCode = ActionBindings(.globalDefaults).overlaid(with: vsCodeProfile)
        #expect(catalog.bindings(forBundleIdentifier: VSCodeProfileTests.bundleIdentifier) == vsCode)
    }

    @Test(arguments: [
        (Gesture(.down, .up), "⌘I"),
        (Gesture(.left, .down), "⌘C"),
        (Gesture(.right, .down), "⌥⌘V"),
    ] as [(Gesture, String)])
    func postsTheDocumentedShortcut(gesture: Gesture, displayText: String) throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let action = try #require(profile.bindings.action(for: gesture))
        let shortcut = try #require(ActionShortcut.shortcut(for: action))
        #expect(shortcut.displayText == displayText)
    }

    /// Not parameterized: `CGEventFlags` stays out of test arguments under strict concurrency.
    @Test func postedKeysAndFlagsAreExact() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        func shortcut(_ gesture: Gesture) throws -> ActionShortcut {
            let action = try #require(profile.bindings.action(for: gesture))
            return try #require(ActionShortcut.shortcut(for: action))
        }

        let getInfo = try shortcut(Gesture(.down, .up))
        #expect(getInfo.modifiers == [.maskCommand])
        #expect(getInfo.characters == Array("i".utf16))
        #expect(getInfo.fallbackKeyCode == CGKeyCode(kVK_ANSI_I))

        let copy = try shortcut(Gesture(.left, .down))
        #expect(copy.modifiers == [.maskCommand])
        #expect(copy.characters == Array("c".utf16))
        #expect(copy.fallbackKeyCode == CGKeyCode(kVK_ANSI_C))

        let moveHere = try shortcut(Gesture(.right, .down))
        #expect(moveHere.modifiers == [.maskCommand, .maskAlternate])
        #expect(!moveHere.modifiers.contains(.maskShift))
        #expect(!moveHere.modifiers.contains(.maskControl))
        #expect(moveHere.characters == Array("v".utf16))
        #expect(moveHere.fallbackKeyCode == CGKeyCode(kVK_ANSI_V))
    }
}
