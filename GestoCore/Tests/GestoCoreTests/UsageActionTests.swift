import Testing
import GestoCore

@Suite("UsageAction")
struct UsageActionTests {
    @Test("every built-in action round-trips through its storage key")
    func builtInRoundTrip() {
        for action in GestureAction.allCases {
            let usage = UsageAction.builtIn(action)
            #expect(UsageAction(storageKey: usage.storageKey) == usage)
        }
    }

    @Test("every system function round-trips through its storage key")
    func systemRoundTrip() {
        for function in SystemFunction.allCases {
            let usage = UsageAction.system(function)
            #expect(UsageAction(storageKey: usage.storageKey) == usage)
        }
    }

    @Test("a profile shortcut title containing a colon round-trips")
    func customWithColon() {
        let usage = UsageAction.custom(title: "A: B")
        #expect(usage.storageKey == "custom:A: B")
        #expect(UsageAction(storageKey: usage.storageKey) == usage)
    }

    @Test("a user shortcut id round-trips")
    func userShortcutRoundTrip() {
        let usage = UsageAction.userShortcut(id: "6F1C2A90-0000-4000-8000-000000000001")
        #expect(usage.storageKey == "userShortcut:6F1C2A90-0000-4000-8000-000000000001")
        #expect(UsageAction(storageKey: usage.storageKey) == usage)
    }

    @Test("unknown prefixes and empty or unknown values stay unrecognized and keep their key")
    func unknownKeys() {
        for key in ["foo:bar", "builtIn:doesNotExist", "activateApp:", "userShortcut:", "system:noSuchFunction", "nocolon"] {
            let usage = UsageAction(storageKey: key)
            #expect(usage == .unrecognized(key))
            #expect(usage.storageKey == key)
        }
    }

    @Test("only ring launches do not count as gestures")
    func countsAsGesture() {
        #expect(UsageAction.builtIn(.back).countsAsGesture)
        #expect(UsageAction.userShortcut(id: "x").countsAsGesture)
        #expect(UsageAction.custom(title: "x").countsAsGesture)
        #expect(UsageAction.activateApp(bundleIdentifier: "com.apple.finder").countsAsGesture)
        #expect(!UsageAction.ringLaunch(bundleIdentifier: "com.apple.Safari").countsAsGesture)
    }

    @Test("bound actions map to their usage action")
    func fromBoundAction() {
        #expect(UsageAction(.builtIn(.undo)) == .builtIn(.undo))
        #expect(UsageAction(.system(.volumeUp)) == .system(.volumeUp))
        let finder = LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!
        #expect(UsageAction(.activateApp(finder)) == .activateApp(bundleIdentifier: "com.apple.finder"))
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        #expect(UsageAction(.custom(CustomAction(title: "Reload", keys: keys))) == .custom(title: "Reload"))
        #expect(UsageAction(.custom(CustomAction(title: "Reload", keys: keys, userShortcutID: "A"))) == .userShortcut(id: "A"))
    }

    @Test("a long profile shortcut title is cut when recording and when reading")
    func longCustomTitleIsCapped() throws {
        let long = String(repeating: "a", count: 200)
        let capped = String(repeating: "a", count: UsageAction.maximumCustomTitleLength)
        let keys = try #require(KeyCombination(key: "r", modifiers: [.command]))
        #expect(UsageAction(.custom(CustomAction(title: long, keys: keys))) == .custom(title: capped))
        #expect(UsageAction(storageKey: "custom:" + long) == .custom(title: capped))
        // A title at the limit is kept as it is.
        #expect(UsageAction(storageKey: "custom:" + capped) == .custom(title: capped))
    }

    @Test("a renamed user shortcut keeps its usage key")
    func renamedUserShortcutKeepsKey() {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        let before = UserShortcut(id: "A", title: "Reload", keys: keys)!
        let after = UserShortcut(id: "A", title: "Reload window", keys: keys)!
        #expect(UsageAction(.custom(before.customAction)) == UsageAction(.custom(after.customAction)))
    }
}
