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

    @Test("Escape with command is a key, not a cancel")
    func escapeWithCommandIsAKey() {
        #expect(
            ShortcutKeyMonitor.keyEvent(keyCode: 53, modifierFlags: [.command], character: nil)
                == .key(character: nil, modifiers: [.command])
        )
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
