import AppKit
import GestoCore
import Testing
@testable import Gesto

@MainActor
@Suite("Shortcut key monitor")
struct ShortcutKeyMonitorTests {
    @Test("Modifier mapping covers all four modifiers")
    func modifierMappingCoversFourModifiers() {
        let flags: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
        #expect(ShortcutModifiers(flags) == [.command, .shift, .option, .control])
    }

    @Test("Modifier mapping ignores caps lock and function")
    func modifierMappingIgnoresCapsLockAndFunction() {
        let flags: NSEvent.ModifierFlags = [.capsLock, .function, .command]
        #expect(ShortcutModifiers(flags) == [.command])
    }

    @Test("Plain escape cancels the recording")
    func plainEscapeCancels() {
        #expect(ShortcutKeyMonitor.keyEvent(keyCode: 53, modifierFlags: [], character: nil) == .escape)
    }

    @Test("Escape with command is the Escape key, not a cancel")
    func escapeWithCommandIsTheEscapeKey() {
        #expect(
            ShortcutKeyMonitor.keyEvent(keyCode: 53, modifierFlags: [.command], character: nil)
                == .special(.escape, modifiers: [.command])
        )
    }

    @Test("Special key codes map to special events")
    func specialKeyCodesMapToSpecialEvents() {
        let codes: [(UInt16, SpecialKey)] = [
            (123, .leftArrow), (124, .rightArrow), (126, .upArrow), (125, .downArrow),
            (48, .tab), (49, .space), (116, .pageUp), (121, .pageDown), (115, .home), (119, .end),
        ]
        for (code, key) in codes {
            let event = ShortcutKeyMonitor.keyEvent(keyCode: code, modifierFlags: [.command], character: " ")
            #expect(event == .special(key, modifiers: [.command]), "code \(code) should be \(key)")
        }
    }

    @Test("Arrow with the numeric pad and function flags is a special key")
    func arrowWithNumericPadFlagIsSpecial() {
        let event = ShortcutKeyMonitor.keyEvent(
            keyCode: 123, modifierFlags: [.numericPad, .function, .command], character: nil)
        #expect(event == .special(.leftArrow, modifiers: [.command]))
    }

    @Test("Unmodified arrow is a special key without modifiers")
    func unmodifiedArrowIsSpecial() {
        let event = ShortcutKeyMonitor.keyEvent(keyCode: 124, modifierFlags: [.numericPad, .function], character: nil)
        #expect(event == .special(.rightArrow, modifiers: []))
    }

    @Test("Keypad key drops its character")
    func numericPadDropsCharacter() {
        let event = ShortcutKeyMonitor.keyEvent(keyCode: 83, modifierFlags: [.numericPad, .command], character: "1")
        #expect(event == .key(character: nil, modifiers: [.command]))
    }

    @Test("Regular key passes its character and modifiers")
    func regularKeyPassesCharacter() {
        let event = ShortcutKeyMonitor.keyEvent(keyCode: 15, modifierFlags: [.command, .shift], character: "r")
        #expect(event == .key(character: "r", modifiers: [.command, .shift]))
    }
}
