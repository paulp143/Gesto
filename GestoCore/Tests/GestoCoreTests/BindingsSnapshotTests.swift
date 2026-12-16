import Testing
@testable import GestoCore

/// Renderer for the canonical binding text that the interface snapshots pin (issue #272).
@Suite("Bindings snapshot")
struct BindingsSnapshotTests {
    static let notes = LauncherApp(bundleIdentifier: "com.apple.Notes", name: "Notes")!

    static func shortcut(_ key: Character, _ modifiers: ShortcutModifiers, title: String = "Reload") -> CustomAction {
        CustomAction(title: title, keys: KeyCombination(key: key, modifiers: modifiers)!)
    }

    @Test func gestureTextJoinsRawValues() {
        #expect(BindingsSnapshot.gestureText(Gesture(.up, .left)) == "up left")
        #expect(BindingsSnapshot.gestureText(.empty) == "")
    }

    @Test func keysTextOrdersModifiers() {
        #expect(BindingsSnapshot.keysText(KeyCombination(key: "t", modifiers: [.shift, .command])!) == "command+shift+t")
        #expect(BindingsSnapshot.keysText(KeyCombination(special: .escape, modifiers: [])!) == "escape")
    }

    @Test func referenceTextCoversEveryCase() {
        #expect(BindingsSnapshot.referenceText(.builtIn(.back)) == "action\tback")
        #expect(BindingsSnapshot.referenceText(.system(.volumeUp)) == "system\tvolumeUp")
        #expect(BindingsSnapshot.referenceText(.activateApp(Self.notes)) == "app\tcom.apple.Notes\tNotes")
        #expect(BindingsSnapshot.referenceText(.userShortcut(id: "fixture-shortcut")) == "userShortcut\tfixture-shortcut")
        #expect(BindingsSnapshot.referenceText(.profileShortcut(title: "Reload Window")) == "profileShortcut\tReload Window")
    }

    @Test func actionTextCoversEveryCase() {
        #expect(BindingsSnapshot.actionText(.builtIn(.back)) == "action\tback")
        #expect(BindingsSnapshot.actionText(.system(.volumeUp)) == "system\tvolumeUp")
        #expect(BindingsSnapshot.actionText(.activateApp(Self.notes)) == "app\tcom.apple.Notes\tNotes")
        #expect(BindingsSnapshot.actionText(.custom(Self.shortcut("r", .command))) == "shortcut\tReload\tcommand+r")
    }

    @Test func mapLinesAreInHintOrder() {
        let map = ActionMap([Gesture(.right): .forward, Gesture(.up): .back, Gesture(.up, .left): .undo])
        #expect(BindingsSnapshot.lines(for: map) == [
            "up\taction\tback",
            "right\taction\tforward",
            "up left\taction\tundo",
        ])
    }

    @Test func profileLinesListBindingsTemplatesAndUnbound() {
        let profile = ActionProfile(
            bundleIdentifier: "com.example.editor",
            source: "com.example.editor.json",
            bindings: ActionBindings([Gesture(.down): .builtIn(.back)]),
            unbound: [Gesture(.left)],
            templates: ActionBindings([Gesture(.up): .custom(Self.shortcut("r", .command))])
        )
        #expect(BindingsSnapshot.lines(for: profile) == [
            "down\taction\tback",
            "up\ttemplate\tshortcut\tReload\tcommand+r",
            "left\tunbound",
        ])
    }
}
