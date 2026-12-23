import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Shortcut capture")
struct ShortcutCaptureTests {
    private static let ctrl: UInt32 = 2
    private static let shift: UInt32 = 1
    private static let alt: UInt32 = 4
    private static let superKey: UInt32 = 8
    private static let altGr: UInt32 = 16

    /// Presses the key with the evdev `code`; GTK reports the X keycode, evdev + 8.
    private func press(_ code: UInt16, _ modifiers: UInt32 = 0, label: String = "", layout: LinuxKeyboardLayout = .us) -> ShortcutCapture.Event {
        var capture = ShortcutCapture(layout: layout)
        return capture.handle(kind: 1, code: UInt32(code) + 8, modifiers: modifiers, label: label)
    }

    private func recorded(_ event: ShortcutCapture.Event) -> RecordedShortcut? {
        if case .recorded(let shortcut) = event { shortcut } else { nil }
    }

    private func isRejected(_ event: ShortcutCapture.Event) -> Bool {
        if case .rejected = event { true } else { false }
    }

    /// What the daemon sends for a recorded combination is the pressed key, on every layout.
    @Test(arguments: LinuxKeyboardLayout.allCases)
    func everyRecordedKeyIsSentAsPressed(layout: LinuxKeyboardLayout) {
        var count = 0
        for code in UInt16(1)...248 {
            guard let shortcut = recorded(press(code, Self.ctrl, layout: layout)) else { continue }
            #expect(LinuxKeyStroke(shortcut.keys, layout: layout)?.key == code, "code \(code)")
            count += 1
        }
        #expect(count > 30)
    }

    @Test func controlAndALetterIsRecorded() throws {
        let shortcut = try #require(recorded(press(44, Self.ctrl, label: "z")))
        #expect(shortcut.keys == KeyCombination(key: "z", modifiers: .control))
        #expect(shortcut.suggestedTitle == "Strg+Z")
    }

    @Test func modifiersAreKept() throws {
        let shortcut = try #require(recorded(press(19, Self.ctrl | Self.shift | Self.alt, label: "R")))
        #expect(shortcut.keys.modifiers == [.control, .shift, .option])
        #expect(shortcut.suggestedTitle == "Strg+Alt+Umschalt+R")
    }

    /// On German QWERTZ the key at the US "y" position is labelled Z.
    @Test func theGermanLayoutNamesTheKeyByItsLabel() throws {
        let shortcut = try #require(recorded(press(21, Self.ctrl, label: "Z", layout: .german)))
        #expect(shortcut.keys.character == "z")
    }

    @Test func theNameUsesTheLabelOfTheKey() throws {
        let shortcut = try #require(recorded(press(26, Self.ctrl, label: "Udiaeresis", layout: .german)))
        #expect(shortcut.keys.character == "[")
        #expect(shortcut.suggestedTitle == "Strg+Ü")
    }

    /// Both "-" and "/" point at code 53 on German QWERTZ; the key labelled "-" wins. The key US calls "-" (ß)
    /// types no supported character there.
    @Test func theGermanSpecialCases() throws {
        #expect(try #require(recorded(press(53, Self.ctrl, layout: .german))).keys.character == "-")
        #expect(isRejected(press(12, Self.ctrl, layout: .german)))
    }

    @Test func navigationKeysNeedNoModifier() throws {
        let shortcut = try #require(recorded(press(105, label: "Left")))
        #expect(shortcut.keys == KeyCombination(special: .leftArrow, modifiers: []))
        #expect(recorded(press(102)) != nil)
        #expect(recorded(press(104)) != nil)
    }

    @Test(arguments: [UInt16(30), 15, 57, 14])
    func typingKeysWithoutControlAreRefused(code: UInt16) {
        #expect(isRejected(press(code)))
        #expect(isRejected(press(code, Self.alt)))
        #expect(recorded(press(code, Self.ctrl)) != nil)
    }

    @Test func escapeAloneCancelsButWithAModifierItIsAKey() {
        #expect(press(1) == .cancelled)
        #expect(recorded(press(1, Self.ctrl))?.keys == KeyCombination(special: .escape, modifiers: .control))
    }

    @Test(arguments: [Self.superKey, Self.altGr])
    func superAndAltGrAreRefused(modifier: UInt32) {
        #expect(isRejected(press(30, Self.ctrl | modifier)))
        #expect(isRejected(press(105, modifier)))
    }

    /// F1, F5, F12, F13, Delete, Return, keypad 5 and keypad Enter.
    @Test(arguments: [UInt16(59), 63, 88, 183, 111, 28, 76, 96])
    func unsupportedKeysAreRefused(code: UInt16) {
        #expect(isRejected(press(code, Self.ctrl)))
    }

    /// Shift, Control, Alt, AltGr, Super, Caps Lock, Num Lock.
    @Test(arguments: [UInt16(42), 29, 56, 100, 125, 58, 69])
    func modifiersAndLocksAloneKeepWaiting(code: UInt16) {
        #expect(press(code) == .waiting)
        #expect(press(code, Self.ctrl) == .waiting)
    }

    @Test func buttonsAndModifierChangesAreIgnored() {
        var capture = ShortcutCapture(layout: .us)
        #expect(capture.handle(kind: 0, code: 1, modifiers: 2, label: "") == .waiting)
        #expect(capture.handle(kind: 2, code: 0, modifiers: 2, label: "") == .waiting)
    }

    @Test func theReasonsAreGivenInTheLanguageOfTheUser() {
        let german = Localization.$override.withValue(.german) { press(30) }
        let english = Localization.$override.withValue(.english) { press(30) }
        #expect(german != english)
    }
}
