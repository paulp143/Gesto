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
        // 16 is AltGr, which the trigger recorder does not use (issue #345).
        #expect(LinuxTriggerMapping.pointerModifiers(gestoBits: 16 | 2) == [.control])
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

    @Test func plainButtonsNeedNoCapability() {
        for availability in [TriggerAvailability.pending, .available([])] {
            for trigger in [GestureTrigger.secondaryButtonDrag, .middleButtonDrag] {
                let effective = LinuxTriggerMapping.effective(trigger, availability: availability)
                #expect(effective == EffectiveTrigger(trigger: trigger, reportsProblem: false))
            }
        }
    }

    @Test func effectiveFallsBackToRightDrag() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        let all = TriggerAvailability.available([.modifiedButtons, .keys])
        let buttonsOnly = TriggerAvailability.available([.modifiedButtons])
        let keysOnly = TriggerAvailability.available([.keys])
        let none = TriggerAvailability.available([])
        let fallback = EffectiveTrigger(trigger: .secondaryButtonDrag, reportsProblem: true)
        #expect(LinuxTriggerMapping.effective(key, availability: all) == EffectiveTrigger(trigger: key, reportsProblem: false))
        #expect(LinuxTriggerMapping.effective(key, availability: buttonsOnly) == fallback)
        #expect(LinuxTriggerMapping.effective(key, availability: none) == fallback)
        #expect(LinuxTriggerMapping.effective(.optionPrimaryButtonDrag, availability: buttonsOnly)
            == EffectiveTrigger(trigger: .optionPrimaryButtonDrag, reportsProblem: false))
        #expect(LinuxTriggerMapping.effective(.optionPrimaryButtonDrag, availability: keysOnly) == fallback)
        #expect(LinuxTriggerMapping.effective(.optionPrimaryButtonDrag, availability: none) == fallback)
    }

    /// GNOME takes the release of Super alone and opens the overview, so no trigger with Super is offered there.
    @Test func underGnomeWaylandNoTriggerWithSuperIsOffered() throws {
        let all = TriggerAvailability.available([.modifiedButtons, .keys])
        let withSuper = [
            try #require(GestureTrigger(holding: [.command])),
            try #require(GestureTrigger(holding: [.command, .option])),
            try #require(GestureTrigger(button: .primary, modifiers: [.command])),
            GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")), modifiers: [.command]),
            GestureTrigger(key: try #require(TriggerKey(code: 125, label: "Super"))),
            GestureTrigger(key: try #require(TriggerKey(code: 126, label: "Super"))),
        ]
        for trigger in withSuper {
            #expect(!LinuxTriggerMapping.isOffered(trigger, session: .gnomeWayland))
            #expect(LinuxTriggerMapping.effective(trigger, availability: all, session: .gnomeWayland)
                == EffectiveTrigger(trigger: .secondaryButtonDrag, reportsProblem: true))
            #expect(LinuxTriggerMapping.effective(trigger, availability: all, session: .x11)
                == EffectiveTrigger(trigger: trigger, reportsProblem: false))
            #expect(LinuxTriggerMapping.effective(trigger, availability: all)
                == EffectiveTrigger(trigger: trigger, reportsProblem: false))
        }
        #expect(LinuxTriggerMapping.isOffered(.optionPrimaryButtonDrag, session: .gnomeWayland))
    }

    /// A provider that is not connected yet (start, locked screen) is no problem the user has to see.
    @Test func aPendingProviderFallsBackSilently() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        for trigger in [key, .optionPrimaryButtonDrag] {
            #expect(LinuxTriggerMapping.effective(trigger, availability: .pending)
                == EffectiveTrigger(trigger: .secondaryButtonDrag, reportsProblem: false))
        }
    }
}
