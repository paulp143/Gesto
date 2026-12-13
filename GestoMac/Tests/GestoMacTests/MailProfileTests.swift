import Foundation
import GestoCore
import Testing

/// Pins the shipped Apple Mail profile (issue #260). A typo in `Profiles/com.apple.mail.json` would
/// only change a gesture silently, so it must fail here.
@Suite("Mail profile")
struct MailProfileTests {
    static let bundleIdentifier = "com.apple.mail"

    /// The only global gestures the Mail profile overrides, on purpose: Rename (←↑) becomes
    /// Get New Mail and New Folder (↓←) becomes Forward.
    static let documentedOverrides: Set<Gesture> = [Gesture(.left, .up), Gesture(.down, .left)]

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
            Gesture(.left, .up): custom("Get New Mail", "n", [.shift, .command]),
            Gesture(.right, .up): custom("New Message", "n", [.command]),
            Gesture(.left, .down): custom("Reply", "r", [.command]),
            Gesture(.right, .down): custom("Reply All", "r", [.shift, .command]),
            Gesture(.down, .left): custom("Forward", "f", [.shift, .command]),
            Gesture(.up, .left, .down): custom("Archive", "a", [.control, .command]),
            Gesture(.down, .right, .up): customSpecial("Move to Trash", .backspace, [.command]),
            Gesture(.down, .left, .down): custom("Mark as Read or Unread", "u", [.shift, .command]),
        ])
    }

    @Test func shipsUnderBundleIdentifierFileName() {
        let profile = Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier)
        #expect(profile?.source == "com.apple.mail.json")
        #expect(profile?.bundleIdentifier == Self.bundleIdentifier)
    }

    @Test func activeBindingsAreTheEight() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let expected = try Self.expectedBindings()
        #expect(profile.bindings == expected)
    }

    @Test func shipsWithoutTemplates() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        #expect(profile.templates.actions.isEmpty)
    }

    @Test func onlyDocumentedGlobalGesturesAreOverridden() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        for gesture in profile.bindings.actions.keys where ActionMap.globalDefaults.reference(for: gesture) != nil {
            #expect(
                Self.documentedOverrides.contains(gesture),
                "\(gesture) overrides a global gesture that is not documented in the Mail profile"
            )
        }
    }

    @Test func overridesAreExactlyRenameAndNewFolder() {
        #expect(ActionMap.globalDefaults.reference(for: Gesture(.left, .up)) == .builtIn(.rename))
        #expect(ActionMap.globalDefaults.reference(for: Gesture(.down, .left)) == .builtIn(.newFolder))
        #expect(Self.documentedOverrides.count == 2)
    }

    @Test func backAndForwardAndCloseTabStayGlobal() {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(bindings.action(for: Gesture(.right)) == .builtIn(.forward))
        #expect(bindings.action(for: Gesture(.left, .right)) == .builtIn(.closeTab))
    }

    @Test func titlesAreEnglishAndUnique() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        var titles: [String] = []
        for (_, action) in profile.bindings.actions {
            if case .custom(let custom) = action {
                titles.append(custom.title)
            }
        }
        #expect(titles.count == 8)
        #expect(Set(titles).count == titles.count)
        for title in titles {
            #expect(!title.isEmpty)
            let isASCII = title.allSatisfy { $0.isASCII }
            #expect(isASCII, "\(title) is not English ASCII text")
        }
    }

    @Test func moveToTrashUsesCommandBackspace() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let action = profile.bindings.action(for: Gesture(.down, .right, .up))
        let expected = try Self.customSpecial("Move to Trash", .backspace, [.command])
        #expect(action == expected)
    }
}
