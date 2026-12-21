import Foundation
import Testing
@testable import GestoCore

/// What the function menu shows for a profile, including the fallback from the bindings (issues #318, #324).
@Suite("Function menu content")
struct FunctionMenuContentTests {
    private func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers = [.command]) -> BoundAction {
        .custom(CustomAction(title: title, keys: KeyCombination(key: ShortcutKey.character(key), modifiers: modifiers)!))
    }

    private func entry(_ title: String, icon: String? = nil) -> FunctionMenuEntry {
        FunctionMenuEntry(title: title, icon: icon, keys: KeyCombination(key: .character("n"), modifiers: [.command])!)
    }

    private func profile(bindings: [Gesture: BoundAction] = [:], menu: [FunctionMenuEntry]? = nil) -> ActionProfile {
        ActionProfile(bundleIdentifier: "com.example.app", source: "app.json", bindings: ActionBindings(bindings), menu: menu)
    }

    @Test func noProfileGivesNil() {
        #expect(FunctionMenuContent(profile: nil) == nil)
    }

    @Test func menuSectionWins() {
        let menu = [entry("New Message", icon: "square.and.pencil")]
        let content = FunctionMenuContent(profile: profile(bindings: [Gesture(.left, .up): custom("Reply", "r")], menu: menu))
        #expect(content?.entries == menu)
    }

    @Test func explicitEmptyMenuGivesNilWithoutFallback() {
        let content = FunctionMenuContent(profile: profile(bindings: [Gesture(.left, .up): custom("Reply", "r")], menu: []))
        #expect(content == nil)
    }

    @Test func fallbackUsesCustomBindingsInHintOrder() throws {
        let content = try #require(FunctionMenuContent(profile: profile(bindings: [
            Gesture(.down, .left): custom("Forward", "f"),
            Gesture(.left): custom("Back", "["),
        ])))
        #expect(content.entries.map(\.title) == ["Back", "Forward"])
        #expect(content.entries[0].keys == KeyCombination(key: .character("["), modifiers: [.command]))
    }

    @Test func fallbackSkipsBuiltInSystemAndAppActions() throws {
        let content = try #require(FunctionMenuContent(profile: profile(bindings: [
            Gesture(.left): .builtIn(.undo),
            Gesture(.right): .system(.volumeUp),
            Gesture(.up): .activateApp(LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!),
            Gesture(.down): custom("Reload", "r"),
        ])))
        #expect(content.entries.map(\.title) == ["Reload"])
    }

    @Test func fallbackSkipsTemplatesAndUnbound() throws {
        // Templates are not in `bindings`, and an unbound gesture has no action, so neither can appear.
        let content = try #require(FunctionMenuContent(profile: ActionProfile(
            bundleIdentifier: "com.example.app",
            source: "app.json",
            bindings: ActionBindings([Gesture(.down): custom("Reload", "r")]),
            unbound: [Gesture(.up)],
            templates: ActionBindings([Gesture(.left): custom("Template", "t")])
        )))
        #expect(content.entries.map(\.title) == ["Reload"])
    }

    @Test func fallbackDeduplicatesTitleAndKeys() throws {
        let content = try #require(FunctionMenuContent(profile: profile(bindings: [
            Gesture(.left): custom("Reload", "r"),
            Gesture(.right): custom("Reload", "r"),
            Gesture(.up): custom("Reload", "s"),
        ])))
        #expect(content.entries.map(\.title) == ["Reload", "Reload"])
        // Hint order puts ↑ before ←, so the ↑ binding (key s) comes first; the duplicate ← (key r) is kept once.
        #expect(content.entries.map { $0.keys.key } == [ShortcutKey.character("s"), ShortcutKey.character("r")])
    }

    @Test func fallbackTitlesAreSanitized() throws {
        // The fallback takes titles from the bindings: the same cleaning applies as for menu entries (security review M1).
        let content = try #require(FunctionMenuContent(profile: profile(bindings: [
            Gesture(.left): custom("A\u{202E}B\tC", "r"),
        ])))
        #expect(content.entries.map(\.title) == ["AB C"])
    }

    @Test func fallbackHasNoIcons() throws {
        let content = try #require(FunctionMenuContent(profile: profile(bindings: [Gesture(.left): custom("Reload", "r")])))
        #expect(content.entries.allSatisfy { $0.icon == nil })
    }

    @Test func fallbackCapsAtMaximum() throws {
        // All gestures of 1 to 3 directions without repeated neighbors: 4 + 12 + 36 = 52, more than the maximum.
        let directions: [Direction] = [.up, .down, .left, .right]
        var gestures: [Gesture] = directions.map { Gesture($0) }
        for first in directions {
            for second in directions where second != first {
                gestures.append(Gesture(first, second))
                for third in directions where third != second {
                    gestures.append(Gesture(first, second, third))
                }
            }
        }
        var bindings: [Gesture: BoundAction] = [:]
        for (index, gesture) in gestures.enumerated() {
            bindings[gesture] = custom("Action \(index)", "a")
        }
        let content = try #require(FunctionMenuContent(profile: profile(bindings: bindings)))
        #expect(content.entries.count == FunctionMenuEntry.maximumCount)
    }

    @Test func noCustomBindingsGivesNil() {
        let content = FunctionMenuContent(profile: profile(bindings: [Gesture(.left): .builtIn(.undo)]))
        #expect(content == nil)
    }
}

@Suite("Bundled profile menu")
struct BundledProfileMenuTests {
    private func profileWithMenu() -> ActionProfile {
        ActionProfile(
            bundleIdentifier: "com.apple.mail",
            source: "com.apple.mail.json",
            bindings: ActionBindings([Gesture(.left): .custom(CustomAction(title: "Reply", keys: KeyCombination(key: .character("r"), modifiers: [.command])!))]),
            menu: [FunctionMenuEntry(title: "New Message", icon: "square.and.pencil", keys: KeyCombination(key: .character("n"), modifiers: [.command])!)]
        )
    }

    @Test func effectiveBundledProfileKeepsMenu() {
        let base = BundledProfileBase(profileWithMenu())
        let effective = GestoSettings().bundledActionProfile(base)
        #expect(effective?.menu == base.profile.menu)
    }

    @Test func switchedOffBundledProfileHasNoMenu() {
        let base = BundledProfileBase(profileWithMenu())
        var settings = GestoSettings()
        settings.setBundledProfileEnabled(false, base: base)
        #expect(settings.bundledActionProfile(base) == nil)
    }

    @Test func userStoredProfileHasNilMenu() throws {
        let stored = try #require(StoredAppProfile(bundleIdentifier: "com.example.user", name: "User"))
        let settings = GestoSettings(appProfiles: [stored])
        let profiles = settings.appProfileActionProfiles()
        #expect(profiles.first?.menu == nil)
    }
}
