import Carbon.HIToolbox
import CoreGraphics
import Foundation
import GestoCore
import Testing

/// Pins the shipped VS Code profile (issues #13, #14, #15). A typo in
/// `Profiles/com.microsoft.VSCode.json` would only change a gesture silently, so it must fail here.
@Suite("VS Code profile")
struct VSCodeProfileTests {
    static let bundleIdentifier = "com.microsoft.VSCode"

    static func loadCatalog() -> ProfileCatalog {
        let files = BundleProfileStorage(directory: ShippedProfilesTests.profilesDirectory).loadProfileFiles()
        return ProfileCatalog.load(files, global: .globalDefaults).catalog
    }

    private static func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers) throws -> BoundAction {
        let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
        return .custom(CustomAction(title: title, keys: keys))
    }

    /// The seven VS Code gestures exactly as documented in README.md (App profiles > VS Code).
    static func expectedBindings() throws -> ActionBindings {
        let hyper: ShortcutModifiers = [.control, .option, .command]
        return try ActionBindings([
            Gesture(.left): custom("Go Back", "-", [.control]),
            Gesture(.right): custom("Go Forward", "-", [.control, .shift]),
            Gesture(.down, .up): custom("Reload Window", "r", hyper),
            Gesture(.left, .right): custom("Close Tab", "w", [.command]),
            Gesture(.right, .down): custom("Run in Terminal", "t", hyper),
            Gesture(.right, .up): custom("Duplicate Workspace", "d", hyper),
            Gesture(.left, .down): custom("New File", "n", hyper),
        ])
    }

    @Test func shippedFilesLoadWithoutErrors() {
        let files = BundleProfileStorage(directory: ShippedProfilesTests.profilesDirectory).loadProfileFiles()
        let result = ProfileCatalog.load(files, global: .globalDefaults)
        #expect(result.errors.isEmpty, "\(result.errors.map(\.description))")
    }

    @Test func profileShipsUnderItsBundleIdentifierFileName() {
        let profile = Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier)
        #expect(profile?.source == "com.microsoft.VSCode.json")
        #expect(profile?.bundleIdentifier == Self.bundleIdentifier)
    }

    @Test func profileBindsExactlyTheDocumentedGestures() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let expected = try Self.expectedBindings()
        #expect(profile.bindings == expected)
    }

    @Test func overlayReplacesBackAndKeepsTheOtherGlobalGestures() throws {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        let expectedProfile = try Self.expectedBindings()
        let expected = ActionBindings(.globalDefaults).overlaid(with: expectedProfile)
        #expect(bindings == expected)
        #expect(bindings.actions.count == ActionBindings(.globalDefaults).actions.count + 3)
        #expect(bindings.action(for: Gesture(.left)) == expectedProfile.action(for: Gesture(.left)))
        #expect(bindings.action(for: Gesture(.right)) == expectedProfile.action(for: Gesture(.right)))
        #expect(bindings.action(for: Gesture(.up, .left)) == .builtIn(.undo))
        #expect(bindings.action(for: Gesture(.up, .right)) == .builtIn(.redo))
        #expect(bindings.action(for: Gesture(.down, .right)) == .builtIn(.hideApp))
        // ←→ is "Close Tab" in the profile and overrides the global close tab gesture.
        #expect(bindings.action(for: Gesture(.left, .right)) == expectedProfile.action(for: Gesture(.left, .right)))
        #expect(bindings.action(for: Gesture(.up, .down)) == .builtIn(.openSettings))
        #expect(bindings.action(for: Gesture(.down)) == .builtIn(.openAppMenu))
    }

    @Test func otherAppsKeepGlobalBindings() {
        let catalog = Self.loadCatalog()
        #expect(catalog.bindings(forBundleIdentifier: "com.apple.TextEdit") == ActionBindings(.globalDefaults))
        #expect(catalog.bindings(forBundleIdentifier: "com.microsoft.VSCodeInsiders") == ActionBindings(.globalDefaults))
    }

    @Test(arguments: [
        (Gesture(.down, .up), "⌃⌥⌘R"),
        (Gesture(.left, .right), "⌘W"),
        (Gesture(.right, .down), "⌃⌥⌘T"),
        (Gesture(.right, .up), "⌃⌥⌘D"),
        (Gesture(.left, .down), "⌃⌥⌘N"),
        (Gesture(.left), "⌃-"),
        (Gesture(.right), "⌃⇧-"),
    ] as [(Gesture, String)])
    func postsTheDocumentedShortcut(gesture: Gesture, displayText: String) throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let action = try #require(profile.bindings.action(for: gesture))
        let shortcut = try #require(ActionShortcut.shortcut(for: action))
        #expect(shortcut.displayText == displayText)
    }

    /// ⌘] is "Indent Line" in VS Code; Go Forward must be ⌃⇧- without ⌘.
    @Test func goForwardPostsControlShiftMinusWithoutCommand() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let action = try #require(profile.bindings.action(for: Gesture(.right)))
        let shortcut = try #require(ActionShortcut.shortcut(for: action))
        #expect(shortcut.modifiers == [.maskControl, .maskShift])
        #expect(!shortcut.modifiers.contains(.maskCommand))
        #expect(shortcut.characters == Array("-".utf16))
        #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_ANSI_Minus))
    }
}
