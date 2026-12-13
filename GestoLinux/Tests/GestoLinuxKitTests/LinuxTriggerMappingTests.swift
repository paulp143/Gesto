import GestoCore
import Testing
@testable import GestoLinuxKit

/// Linux translations of the trigger model (issue #282): evdev and X11 codes, GDK buttons from the recorder.
@Suite("Linux trigger mapping")
struct LinuxTriggerMappingTests {
    @Test func evdevButtonCodesStartAtBtnLeft() {
        #expect(LinuxTriggerMapping.evdevCode(for: .primary) == 0x110)
        #expect(LinuxTriggerMapping.evdevCode(for: .secondary) == 0x111)
        #expect(LinuxTriggerMapping.evdevCode(for: .middle) == 0x112)
        #expect(LinuxTriggerMapping.evdevCode(for: .other(3)) == 0x113)
        #expect(LinuxTriggerMapping.evdevCode(for: .other(8)) == nil)
    }

    @Test func evdevButtonCodesRoundTrip() {
        for number in 0...7 {
            let button = PointerButton(number: number)!
            #expect(LinuxTriggerMapping.button(forEvdevCode: LinuxTriggerMapping.evdevCode(for: button)!) == button)
        }
        #expect(LinuxTriggerMapping.button(forEvdevCode: 0x108) == nil)
    }

    @Test func gdkButtonsMapToGestoButtons() {
        #expect(LinuxTriggerMapping.button(forGDKButton: 1) == .primary)
        #expect(LinuxTriggerMapping.button(forGDKButton: 2) == .middle)
        #expect(LinuxTriggerMapping.button(forGDKButton: 3) == .secondary)
        #expect(LinuxTriggerMapping.button(forGDKButton: 8) == .other(3))
        #expect(LinuxTriggerMapping.button(forGDKButton: 12) == .other(7))
        #expect(LinuxTriggerMapping.button(forGDKButton: 13) == nil)
    }

    @Test func xKeycodesAreEvdevCodesPlusEight() {
        #expect(LinuxTriggerMapping.xKeycode(forEvdev: 67) == 75)
        #expect(LinuxTriggerMapping.evdevKeyCode(forXKeycode: 75) == 67)
        #expect(LinuxTriggerMapping.evdevKeyCode(forXKeycode: 8) == nil)
        #expect(LinuxTriggerMapping.evdevKeyCode(forXKeycode: 257) == nil)
    }

    @Test func xMasksMatchModifiers() {
        #expect(LinuxTriggerMapping.pointerModifiers(xMask: 0x01) == [.shift])
        #expect(LinuxTriggerMapping.pointerModifiers(xMask: 0x04) == [.control])
        #expect(LinuxTriggerMapping.pointerModifiers(xMask: 0x08) == [.option])
        #expect(LinuxTriggerMapping.pointerModifiers(xMask: 0x40) == [.command])
        #expect(LinuxTriggerMapping.pointerModifiers(xMask: 0x02 | 0x10) == [])
        #expect(LinuxTriggerMapping.xMask(for: [.control, .command]) == 0x04 | 0x40)
    }

    @Test func grabVariantsCoverLockAndMod2() {
        let variants = LinuxTriggerMapping.grabModifierVariants(for: [.option])
        let expected: Set<UInt32> = [0x08, 0x0A, 0x18, 0x1A]
        #expect(Set(variants) == expected)
    }

    @Test func gestoBitsMapToModifiers() {
        #expect(LinuxTriggerMapping.pointerModifiers(gestoBits: 1 | 8) == [.shift, .command])
        #expect(LinuxTriggerMapping.pointerModifiers(gestoBits: 2) == [.control])
    }

    @Test func modifierKeyCodesIncludeBothSides() {
        #expect(Set(LinuxTriggerMapping.modifierKeyCodes(for: [.control])) == [29, 97])
        #expect(Set(LinuxTriggerMapping.modifierKeyCodes(for: [.shift])) == [42, 54])
        #expect(Set(LinuxTriggerMapping.modifierKeyCodes(for: [.option])) == [56, 100])
        #expect(Set(LinuxTriggerMapping.modifierKeyCodes(for: [.command])) == [125, 126])
    }

    @Test func typingKeysAreLettersDigitsAndEditingKeys() {
        #expect(LinuxTriggerMapping.isTypingKey(30))
        #expect(LinuxTriggerMapping.isTypingKey(28))
        #expect(LinuxTriggerMapping.isTypingKey(57))
        #expect(!LinuxTriggerMapping.isTypingKey(67))
        #expect(!LinuxTriggerMapping.isTypingKey(29))
    }

    @Test func recorderInputsFromGtkEvents() throws {
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        #expect(LinuxTriggerMapping.recorderInput(kind: 0, code: 8, modifiers: 2 | 4, label: "")
            == .pointerDown(.other(3), modifiers: [.control, .option]))
        #expect(LinuxTriggerMapping.recorderInput(kind: 1, code: 75, modifiers: 0, label: "F9")
            == .keyDown(key, modifiers: [], isCancelKey: false))
        // Escape is a valid key; the recorder ends the recording on `isCancelKey` before it looks at the key.
        let escape = try #require(TriggerKey(code: 1, label: "Escape"))
        #expect(LinuxTriggerMapping.recorderInput(kind: 1, code: 9, modifiers: 0, label: "Escape")
            == .keyDown(escape, modifiers: [], isCancelKey: true))
        #expect(LinuxTriggerMapping.recorderInput(kind: 1, code: 8, modifiers: 0, label: "") == .keyDown(nil, modifiers: [], isCancelKey: false))
        #expect(LinuxTriggerMapping.recorderInput(kind: 2, code: 0, modifiers: 2, label: "")
            == .modifiersChanged([.control]))
        #expect(LinuxTriggerMapping.recorderInput(kind: 0, code: 13, modifiers: 0, label: "") == nil)
    }

    @Test func requiresX11ForKeysAndModifiers() throws {
        #expect(!LinuxTriggerMapping.requiresX11(.secondaryButtonDrag))
        #expect(!LinuxTriggerMapping.requiresX11(.middleButtonDrag))
        #expect(LinuxTriggerMapping.requiresX11(.optionPrimaryButtonDrag))
        #expect(LinuxTriggerMapping.requiresX11(GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))))
    }

    @Test func effectiveFallsBackToRightDrag() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        #expect(LinuxTriggerMapping.effective(key, hasX11: true, hasXInput: true) == key)
        #expect(LinuxTriggerMapping.effective(key, hasX11: true, hasXInput: false) == .secondaryButtonDrag)
        #expect(LinuxTriggerMapping.effective(key, hasX11: false, hasXInput: true) == .secondaryButtonDrag)
        #expect(LinuxTriggerMapping.effective(.optionPrimaryButtonDrag, hasX11: true, hasXInput: false) == .optionPrimaryButtonDrag)
        #expect(LinuxTriggerMapping.effective(.optionPrimaryButtonDrag, hasX11: false, hasXInput: false) == .secondaryButtonDrag)
        #expect(LinuxTriggerMapping.effective(.middleButtonDrag, hasX11: false, hasXInput: false) == .middleButtonDrag)
    }
}
