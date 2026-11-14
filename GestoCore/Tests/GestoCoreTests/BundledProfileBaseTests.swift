import Foundation
import Testing
@testable import GestoCore

@Suite("BundledProfileBase")
struct BundledProfileBaseTests {
    private func vsCodeLike(
        reloadKeys: KeyCombination = KeyCombination(key: "r", modifiers: [.control, .option, .command])!
    ) -> ActionProfile {
        let bindings = ActionBindings([
            Gesture(.down, .up): .custom(CustomAction(title: "Reload Window", keys: reloadKeys)),
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
            Gesture(.left): .custom(CustomAction(title: "Go Back", keys: KeyCombination(key: "-", modifiers: [.control])!)),
            Gesture(.up, .left): .builtIn(.undo),
        ])
        return ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: bindings
        )
    }

    @Test("references map custom to profileShortcut and built-in to builtIn")
    func referencesMapping() {
        let base = BundledProfileBase(vsCodeLike())
        #expect(base.references[Gesture(.down, .up)] == .profileShortcut(title: "Reload Window"))
        #expect(base.references[Gesture(.up, .left)] == .builtIn(.undo))
    }

    @Test("shortcuts dictionary returns the CustomAction for title")
    func shortcutsLookup() {
        let base = BundledProfileBase(vsCodeLike())
        let closeTab = base.shortcuts["Close Tab"]
        #expect(closeTab?.title == "Close Tab")
        #expect(closeTab?.keys == KeyCombination(key: "w", modifiers: [.command])!)
    }

    @Test("shortcutTitles follows hint order of their gestures")
    func shortcutTitlesHintOrder() {
        let profile = vsCodeLike()
        let base = BundledProfileBase(profile)
        // Gestures in hint order:
        // Gestures: .left, .down .up, .left .right, .up .left
        // Custom shortcuts on .left ("Go Back"), .down .up ("Reload Window"), .left .right ("Close Tab")
        let sortedCustom = profile.bindings.actions.keys
            .sorted { Gesture.precedesInHints($0, $1) }
            .compactMap { gesture -> String? in
                if case .custom(let custom) = profile.bindings.action(for: gesture) {
                    return custom.title
                }
                return nil
            }
        var expectedTitles: [String] = []
        for t in sortedCustom where !expectedTitles.contains(t) {
            expectedTitles.append(t)
        }
        #expect(base.shortcutTitles == expectedTitles)
    }

    @Test("repeated title uses keys of first gesture in hint order and lists title once")
    func repeatedTitleDeduplication() {
        let keys1 = KeyCombination(key: "1", modifiers: [.command])!
        let keys2 = KeyCombination(key: "2", modifiers: [.command])!
        // Suppose gesture A precedes gesture B in hints
        let gFirst = Gesture(.down)
        let gSecond = Gesture(.down, .up)
        #expect(Gesture.precedesInHints(gFirst, gSecond))

        let profile = ActionProfile(
            bundleIdentifier: "com.example.App",
            source: "app.json",
            bindings: ActionBindings([
                gSecond: .custom(CustomAction(title: "Duplicate", keys: keys2)),
                gFirst: .custom(CustomAction(title: "Duplicate", keys: keys1)),
            ])
        )
        let base = BundledProfileBase(profile)
        #expect(base.shortcutTitles == ["Duplicate"])
        #expect(base.shortcuts["Duplicate"]?.keys == keys1)
    }

    @Test("key returns lowercased bundle identifier")
    func keyLowercased() {
        let base = BundledProfileBase(vsCodeLike())
        #expect(base.key == "com.microsoft.vscode")
    }
}
