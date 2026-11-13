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
        #expect(keys.key == "r")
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

    @Test func boundActionDescriptions() {
        let reload = CustomAction(
            title: "Reload Window",
            keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!
        )
        #expect(BoundAction.builtIn(.undo).description == "undo")
        #expect(BoundAction.custom(reload).description == "custom(Reload Window)")
    }
}
