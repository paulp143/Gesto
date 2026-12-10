import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxKeyCode and LinuxKeyStroke")
struct LinuxKeyCodeTests {
    private static func combination(_ key: Character, _ modifiers: ShortcutModifiers) throws -> KeyCombination {
        try #require(KeyCombination(key: key, modifiers: modifiers))
    }

    @Test func everySupportedCharacterHasAUniqueCode() {
        let codes = KeyCombination.supportedKeys.compactMap { LinuxKeyCode.code(for: $0) }
        #expect(codes.count == KeyCombination.supportedKeys.count)
        #expect(Set(codes).count == codes.count)
    }

    @Test func everySpecialKeyHasACode() {
        let codes = SpecialKey.allCases.map { LinuxKeyCode.code(for: $0) }
        #expect(Set(codes).count == SpecialKey.allCases.count)
    }

    @Test func spotValues() {
        #expect(LinuxKeyCode.code(for: "w") == 17)
        #expect(LinuxKeyCode.code(for: "z") == 44)
        #expect(LinuxKeyCode.code(for: "[") == 26)
        #expect(LinuxKeyCode.code(for: SpecialKey.leftArrow) == 105)
        #expect(LinuxKeyCode.code(for: "ä") == nil)
    }

    @Test func everyTypingStrokeLiesInTheVirtualKeyboardRange() {
        let printable = (0x20...0x7E).compactMap { Unicode.Scalar($0).map(Character.init) }
        let characters = printable + Array("äöüÄÖÜß§€°")
        for layout in LinuxKeyboardLayout.allCases {
            for character in characters {
                guard let strokes = LinuxTextTyping.strokes(for: String(character), layout: layout) else { continue }
                for stroke in strokes {
                    #expect(LinuxKeyCode.virtualKeyboardKeys.contains(stroke.key), "\(character) on \(layout)")
                    for modifier in stroke.modifiers {
                        #expect(LinuxKeyCode.virtualKeyboardKeys.contains(modifier), "\(character) on \(layout)")
                    }
                }
            }
        }
    }

    @Test func allCodesLieInTheVirtualKeyboardRange() {
        let characters = KeyCombination.supportedKeys.compactMap { LinuxKeyCode.code(for: $0) }
        let specials = SpecialKey.allCases.map { LinuxKeyCode.code(for: $0) }
        for code in characters + specials + [LinuxKeyCode.leftCtrl, LinuxKeyCode.leftShift, LinuxKeyCode.leftAlt] {
            #expect(LinuxKeyCode.virtualKeyboardKeys.contains(code))
        }
    }

    @Test func commandWMapsToCtrlW() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("w", .command)))
        #expect(stroke.modifiers == [LinuxKeyCode.leftCtrl])
        #expect(stroke.key == 17)
    }

    @Test func controlCommandSMapsToASingleCtrl() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("s", [.control, .command])))
        #expect(stroke.modifiers == [LinuxKeyCode.leftCtrl])
    }

    @Test func optionLeftMapsToAltLeft() throws {
        let combination = try #require(KeyCombination(special: .leftArrow, modifiers: .option))
        let stroke = try #require(LinuxKeyStroke(combination))
        #expect(stroke.modifiers == [LinuxKeyCode.leftAlt])
        #expect(stroke.key == 105)
    }

    @Test func shiftCommandZMapsToCtrlShiftZ() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("z", [.shift, .command])))
        #expect(stroke.modifiers == [LinuxKeyCode.leftCtrl, LinuxKeyCode.leftShift])
        #expect(stroke.key == 44)
    }

    @Test func eventSequenceIsExact() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("z", [.shift, .command])))
        func key(_ code: UInt16, _ value: Int32) -> InputEvent { InputEvent(type: EventType.key, code: code, value: value) }
        #expect(stroke.events == [
            key(29, 1), key(42, 1), .synReport(),
            key(44, 1), .synReport(),
            key(44, 0), .synReport(),
            key(42, 0), key(29, 0), .synReport(),
        ])
    }

    @Test func noModifierStrokeIsJustKeyDownAndUp() throws {
        let combination = try #require(KeyCombination(special: .escape, modifiers: []))
        let stroke = try #require(LinuxKeyStroke(combination))
        #expect(stroke.events.count == 4)
    }

    @Test func releaseEventsReleaseKeyAndEveryModifier() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("z", [.command, .shift])))
        #expect(stroke.releaseEvents == [
            InputEvent(type: EventType.key, code: LinuxKeyCode.leftCtrl, value: 0),
            InputEvent(type: EventType.key, code: LinuxKeyCode.leftShift, value: 0),
            InputEvent(type: EventType.key, code: 44, value: 0),
            .synReport(),
        ])
    }

    @Test func releaseAllModifiersCoversCtrlShiftAltMetaAltGr() {
        let codes = LinuxKeyStroke.releaseAllModifiersEvents.filter { $0.type == EventType.key }.map(\.code)
        #expect(codes == [LinuxKeyCode.leftCtrl, LinuxKeyCode.leftShift, LinuxKeyCode.leftAlt, LinuxKeyCode.rightAlt, LinuxKeyCode.leftMeta])
        #expect(LinuxKeyStroke.releaseAllModifiersEvents.last == .synReport())
    }
    @Test func ctrlZOnGermanSendsKeyY() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("z", .control), layout: .german))
        #expect(stroke.key == 21)
        #expect(stroke.modifiers == [LinuxKeyCode.leftCtrl])
    }

    @Test func ctrlZOnUSSendsKeyZ() throws {
        let stroke = try #require(LinuxKeyStroke(Self.combination("z", .control), layout: .us))
        #expect(stroke.key == 44)
    }

    @Test func rawKeyHasNoModifiers() {
        let stroke = LinuxKeyStroke(rawKey: LinuxKeyCode.volumeUp)
        #expect(stroke.modifiers.isEmpty)
        #expect(stroke.events == [
            InputEvent(type: EventType.key, code: LinuxKeyCode.volumeUp, value: 1),
            .synReport(),
            InputEvent(type: EventType.key, code: LinuxKeyCode.volumeUp, value: 0),
            .synReport(),
        ])
    }

    @Test func mediaCodesMatchKernelHeader() {
        #expect(LinuxKeyCode.mute == 113)
        #expect(LinuxKeyCode.volumeDown == 114)
        #expect(LinuxKeyCode.volumeUp == 115)
        #expect(LinuxKeyCode.playPause == 164)
        #expect(LinuxKeyCode.brightnessDown == 224)
        #expect(LinuxKeyCode.brightnessUp == 225)
        for code in [LinuxKeyCode.mute, LinuxKeyCode.volumeDown, LinuxKeyCode.volumeUp,
                     LinuxKeyCode.playPause, LinuxKeyCode.brightnessDown, LinuxKeyCode.brightnessUp] {
            #expect(LinuxKeyCode.virtualKeyboardKeys.contains(code))
        }
    }
}
