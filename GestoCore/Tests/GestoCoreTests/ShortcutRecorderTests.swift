import Foundation
import Testing
@testable import GestoCore

@Suite("Shortcut recorder")
struct ShortcutRecorderTests {
    @Test("Accepts ⌘⇧R")
    func acceptsCommandShiftR() {
        let expected = KeyCombination(key: "r", modifiers: [.command, .shift])!
        #expect(ShortcutRecorder.evaluate(character: "r", modifiers: [.command, .shift]) == .accepted(expected))
    }

    @Test("Lowercases uppercase character")
    func lowercasesUppercaseCharacter() {
        let expected = KeyCombination(key: "r", modifiers: [.command, .shift])!
        #expect(ShortcutRecorder.evaluate(character: "R", modifiers: [.command, .shift]) == .accepted(expected))
    }

    @Test("Control only is accepted")
    func controlOnlyIsAccepted() {
        let expected = KeyCombination(key: "k", modifiers: [.control])!
        #expect(ShortcutRecorder.evaluate(character: "k", modifiers: [.control]) == .accepted(expected))
    }

    @Test("Rejects nil character")
    func rejectsNilCharacter() {
        #expect(ShortcutRecorder.evaluate(character: nil, modifiers: [.command]) == .rejected(.unsupportedKey))
    }

    @Test("Rejects unsupported character", arguments: ["ü", "ß", " ", "\t", "§"] as [Character])
    func rejectsUnsupportedCharacter(character: Character) {
        #expect(ShortcutRecorder.evaluate(character: character, modifiers: [.command]) == .rejected(.unsupportedKey))
    }

    @Test(
        "Rejects missing command or control",
        arguments: [
            [],
            [.shift],
            [.option],
            [.shift, .option],
        ] as [ShortcutModifiers]
    )
    func rejectsMissingCommandOrControl(modifiers: ShortcutModifiers) {
        #expect(ShortcutRecorder.evaluate(character: "r", modifiers: modifiers) == .rejected(.missingCommandOrControl))
    }

    @Test("Reports unsupported key before missing modifier")
    func reportsUnsupportedKeyBeforeMissingModifier() {
        #expect(ShortcutRecorder.evaluate(character: "ü", modifiers: []) == .rejected(.unsupportedKey))
    }

    @Test("Accepts navigation keys without modifiers", arguments: [
        SpecialKey.leftArrow, .rightArrow, .upArrow, .downArrow, .escape, .pageUp, .pageDown, .home, .end,
    ])
    func acceptsSpecialKeyWithoutModifiers(key: SpecialKey) {
        let keys = KeyCombination(special: key, modifiers: [])!
        #expect(ShortcutRecorder.evaluate(special: key, modifiers: []) == .accepted(keys))
    }

    @Test("Accepts command-Tab and command-Space, which are not reserved")
    func acceptsCommandTabAndCommandSpace() {
        let tab = KeyCombination(special: .tab, modifiers: [.command])!
        let space = KeyCombination(special: .space, modifiers: [.command])!
        #expect(ShortcutRecorder.evaluate(special: .tab, modifiers: [.command]) == .accepted(tab))
        #expect(ShortcutRecorder.evaluate(special: .space, modifiers: [.command]) == .accepted(space))
    }

    @Test("Accepts control-Space and control-Tab")
    func acceptsControlSpaceAndControlTab() {
        let tab = KeyCombination(special: .tab, modifiers: [.control])!
        let space = KeyCombination(special: .space, modifiers: [.control])!
        #expect(ShortcutRecorder.evaluate(special: .tab, modifiers: [.control]) == .accepted(tab))
        #expect(ShortcutRecorder.evaluate(special: .space, modifiers: [.control]) == .accepted(space))
    }

    @Test("Rejects Space and Tab without command or control")
    func rejectsUnmodifiedSpaceAndTab() {
        for key in [SpecialKey.space, .tab] {
            for modifiers: ShortcutModifiers in [[], [.shift], [.option]] {
                #expect(ShortcutRecorder.evaluate(special: key, modifiers: modifiers) == .rejected(.missingCommandOrControl))
            }
        }
    }

    @Test("Accepts shift-arrow and option-Escape")
    func acceptsShiftArrowAndOptionEscape() {
        let arrow = KeyCombination(special: .downArrow, modifiers: [.shift])!
        let escape = KeyCombination(special: .escape, modifiers: [.option])!
        #expect(ShortcutRecorder.evaluate(special: .downArrow, modifiers: [.shift]) == .accepted(arrow))
        #expect(ShortcutRecorder.evaluate(special: .escape, modifiers: [.option]) == .accepted(escape))
    }

    @Test("Reserved list stays unchanged and holds no special keys")
    func reservedListUnchangedBySpecialKeys() {
        #expect(SystemShortcuts.reserved.count == 10)
        #expect(SystemShortcuts.reserved.allSatisfy { keys in
            if case .character = keys.key { true } else { false }
        })
    }

    @Test("Rejects every reserved combination")
    func rejectsEveryReservedCombination() {
        for keys in SystemShortcuts.reserved {
            #expect(
                ShortcutRecorder.evaluate(character: keys.character, modifiers: keys.modifiers)
                    == .rejected(.reservedBySystem(keys))
            )
        }
    }

    @Test("Reserved match needs exact modifiers")
    func reservedMatchNeedsExactModifiers() {
        let qCommandOption = KeyCombination(key: "q", modifiers: [.command, .option])!
        #expect(ShortcutRecorder.evaluate(character: "q", modifiers: [.command, .option]) == .accepted(qCommandOption))

        let threeCommand = KeyCombination(key: "3", modifiers: [.command])!
        #expect(ShortcutRecorder.evaluate(character: "3", modifiers: [.command]) == .accepted(threeCommand))
    }

    @Test("Reserved list has ten entries")
    func reservedListHasTenEntries() {
        #expect(SystemShortcuts.reserved.count == 10)
    }

    @Test("Every reserved entry is valid")
    func everyReservedEntryIsValid() {
        for keys in SystemShortcuts.reserved {
            #expect(keys.character.map(KeyCombination.isSupportedKey) == true)
        }
    }
}
