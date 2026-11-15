import Carbon.HIToolbox
import CoreGraphics
import GestoCore
import Testing

@Suite("ActionShortcut for profile shortcuts")
struct CustomActionShortcutTests {
    private func controlOptionCommandR() throws -> KeyCombination {
        try #require(KeyCombination(key: "r", modifiers: [.control, .option, .command]))
    }

    @Test func customShortcutForControlOptionCommandR() throws {
        let shortcut = try #require(ActionShortcut(keys: try controlOptionCommandR()))
        #expect(shortcut.characters == Array("r".utf16))
        #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_ANSI_R))
        #expect(shortcut.modifiers == [.maskControl, .maskAlternate, .maskCommand])
    }

    @Test func eventFlagsMapsEachModifier() {
        #expect(ActionShortcut.eventFlags([]) == [])
        #expect(ActionShortcut.eventFlags(.command) == .maskCommand)
        #expect(ActionShortcut.eventFlags(.shift) == .maskShift)
        #expect(ActionShortcut.eventFlags(.option) == .maskAlternate)
        #expect(ActionShortcut.eventFlags(.control) == .maskControl)
    }

    @Test func builtInBoundActionMatchesGestureAction() {
        for action in GestureAction.allCases {
            #expect(ActionShortcut.shortcut(for: BoundAction.builtIn(action)) == ActionShortcut.shortcut(for: action))
        }
    }

    @Test func customDisplayText() throws {
        let shortcut = try #require(ActionShortcut(keys: try controlOptionCommandR()))
        #expect(shortcut.displayText == "⌃⌥⌘R")
    }

    @Test func controlShiftMinusForGoForward() throws {
        let keys = try #require(KeyCombination(key: "-", modifiers: [.control, .shift]))
        let shortcut = try #require(ActionShortcut(keys: keys))
        #expect(shortcut.characters == Array("-".utf16))
        #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_ANSI_Minus))
        #expect(shortcut.modifiers == [.maskControl, .maskShift])
        #expect(shortcut.displayText == "⌃⇧-")
    }

    private func special(_ key: SpecialKey, _ modifiers: ShortcutModifiers = []) throws -> KeyCombination {
        try #require(KeyCombination(special: key, modifiers: modifiers))
    }

    @Test func specialKeyShortcutHasNoCharactersAndFixedCode() throws {
        let shortcut = try #require(ActionShortcut(keys: try special(.rightArrow, [.command])))
        #expect(shortcut.characters.isEmpty)
        #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_RightArrow))
    }

    @Test func displayTextForSpecialKeys() throws {
        let expectations: [(KeyCombination, String)] = [
            (try special(.tab, [.command]), "⌘⇥"),
            (try special(.space, [.command]), "⌘␣"),
            (try special(.space, [.control]), "⌃␣"),
            (try special(.rightArrow), "→"),
            (try special(.escape), "⎋"),
            (try special(.pageUp), "⇞"),
            (try special(.pageDown), "⇟"),
            (try special(.home), "↖"),
            (try special(.end), "↘"),
            (try special(.leftArrow, [.command, .option]), "⌥⌘←"),
            (try special(.downArrow, [.shift]), "⇧↓"),
        ]
        for (keys, text) in expectations {
            let shortcut = try #require(ActionShortcut(keys: keys))
            #expect(shortcut.displayText == text, "\(keys.key) should display \(text)")
        }
    }

    @Test func arrowCarriesNumericPadAndFunctionFlags() throws {
        let shortcut = try #require(ActionShortcut(keys: try special(.leftArrow, [.command])))
        #expect(shortcut.modifiers == [.maskCommand, .maskNumericPad, .maskSecondaryFn])
    }
}
