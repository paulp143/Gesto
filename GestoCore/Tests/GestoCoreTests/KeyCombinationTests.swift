import Testing
@testable import GestoCore

@Suite("KeyCombination")
struct KeyCombinationTests {
    @Test func namedMapsAllKnownNames() {
        #expect(ShortcutModifiers.named("command") == .command)
        #expect(ShortcutModifiers.named("shift") == .shift)
        #expect(ShortcutModifiers.named("option") == .option)
        #expect(ShortcutModifiers.named("control") == .control)
        #expect(ShortcutModifiers.knownNames == ["command", "shift", "option", "control"])
    }

    @Test func namedRejectsUnknownNames() {
        #expect(ShortcutModifiers.named("Command") == nil)
        #expect(ShortcutModifiers.named("cmd") == nil)
        #expect(ShortcutModifiers.named("") == nil)
    }

    @Test func acceptsControlOptionCommandR() throws {
        let keys = try #require(KeyCombination(key: "r", modifiers: [.control, .option, .command]))
        #expect(keys.key == .character("r"))
        #expect(keys.modifiers == [.control, .option, .command])
    }

    @Test func acceptsEverySupportedKeyWithCommand() {
        for key in KeyCombination.supportedKeys {
            #expect(KeyCombination(key: key, modifiers: [.command]) != nil, "\(key) should be accepted")
        }
    }

    @Test func rejectsUnsupportedKeys() {
        for key: Character in ["R", "ö", " ", "\n", "F"] {
            #expect(KeyCombination(key: key, modifiers: [.command]) == nil, "\(key) should be rejected")
        }
    }

    @Test func requiresCommandOrControl() {
        #expect(KeyCombination(key: "r", modifiers: []) == nil)
        #expect(KeyCombination(key: "r", modifiers: [.shift]) == nil)
        #expect(KeyCombination(key: "r", modifiers: [.option]) == nil)
        #expect(KeyCombination(key: "r", modifiers: [.shift, .option]) == nil)
        #expect(KeyCombination(key: "r", modifiers: [.control]) != nil)
    }

    @Test func specialKeyRawValuesAreStable() {
        #expect(SpecialKey.allCases.map(\.rawValue) == [
            "leftArrow", "rightArrow", "upArrow", "downArrow", "tab", "space",
            "escape", "pageUp", "pageDown", "home", "end", "backspace",
        ])
    }

    @Test func backspaceNeedsCommandOrControl() {
        #expect(KeyCombination(special: .backspace, modifiers: []) == nil)
        #expect(KeyCombination(special: .backspace, modifiers: [.shift]) == nil)
        #expect(KeyCombination(special: .backspace, modifiers: [.option]) == nil)
        #expect(KeyCombination(special: .backspace, modifiers: [.command]) != nil)
        #expect(KeyCombination(special: .backspace, modifiers: [.control]) != nil)
    }

    @Test(arguments: [SpecialKey.leftArrow, .rightArrow, .upArrow, .downArrow, .escape, .pageUp, .pageDown, .home, .end])
    func acceptsUnmodifiedNavigationKeys(key: SpecialKey) {
        for modifiers: ShortcutModifiers in [[], [.shift], [.option]] {
            #expect(KeyCombination(special: key, modifiers: modifiers) != nil, "\(key) with \(modifiers.names) should be accepted")
        }
    }

    @Test func spaceAndTabNeedCommandOrControl() {
        for key in [SpecialKey.space, .tab] {
            #expect(KeyCombination(special: key, modifiers: []) == nil)
            #expect(KeyCombination(special: key, modifiers: [.shift]) == nil)
            #expect(KeyCombination(special: key, modifiers: [.option]) == nil)
            #expect(KeyCombination(special: key, modifiers: [.command]) != nil)
            #expect(KeyCombination(special: key, modifiers: [.control]) != nil)
        }
    }

    @Test func characterAccessor() throws {
        let letter = try #require(KeyCombination(key: "r", modifiers: [.command]))
        #expect(letter.character == "r")
        let arrow = try #require(KeyCombination(special: .leftArrow, modifiers: []))
        #expect(arrow.character == nil)
    }

    @Test func jsonNameRoundTripsEveryKey() {
        for character in KeyCombination.supportedKeys {
            let key = ShortcutKey.character(character)
            #expect(ShortcutKey(jsonName: key.jsonName) == key)
        }
        for special in SpecialKey.allCases {
            let key = ShortcutKey.special(special)
            #expect(ShortcutKey(jsonName: key.jsonName) == key)
        }
    }

    @Test func unknownJSONNamesAreRejected() {
        for name in ["F5", "Return", "return", "LeftArrow", "", "ab", "R", " "] {
            #expect(ShortcutKey(jsonName: name) == nil, "\(name) should be rejected")
        }
    }

    @Test func boundActionDescriptions() {
        let reload = CustomAction(
            title: "Reload Window",
            keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!
        )
        #expect(BoundAction.builtIn(.undo).description == "undo")
        #expect(BoundAction.custom(reload).description == "custom(Reload Window)")
    }
}
