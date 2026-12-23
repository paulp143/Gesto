import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxKeyboardLayout")
struct LinuxKeyboardLayoutTests {
    @Test func germanSwapsYAndZ() {
        #expect(LinuxKeyboardLayout.german.code(for: "z") == 21)
        #expect(LinuxKeyboardLayout.german.code(for: "y") == 44)
    }

    @Test func germanMinusIsSlashKey() {
        #expect(LinuxKeyboardLayout.german.code(for: "-") == 53)
    }

    @Test func germanFallsBackToUSForBrackets() {
        #expect(LinuxKeyboardLayout.german.code(for: "[") == 26)
    }

    @Test func usMatchesLinuxKeyCode() {
        for character in KeyCombination.supportedKeys {
            #expect(LinuxKeyboardLayout.us.code(for: character) == LinuxKeyCode.code(for: character))
        }
    }

    @Test(arguments: LinuxKeyboardLayout.allCases)
    func everySupportedKeyHasACodeOnEveryLayout(layout: LinuxKeyboardLayout) {
        for character in KeyCombination.supportedKeys {
            #expect(layout.code(for: character) != nil, "\(layout) has no code for \(character)")
        }
        #expect(layout.code(for: "ä") == nil)
    }

    @Test(arguments: [
        ("de", LinuxKeyboardLayout.german),
        ("de(nodeadkeys)", .german),
        (" AT ", .german),
        ("us", .us),
        ("fr", .us),
        ("", .us),
    ])
    func xkbNameMapping(name: String, expected: LinuxKeyboardLayout) {
        #expect(LinuxKeyboardLayout(xkbLayoutName: name) == expected)
    }

    @Test func theLayoutOfAnInputSourceIsItsNameWithoutTheVariant() {
        #expect(XKBLayoutNames.layoutName(fromInputSource: "de+nodeadkeys") == "de")
        #expect(XKBLayoutNames.layoutName(fromInputSource: "us") == "us")
        #expect(XKBLayoutNames.layoutName(fromInputSource: "") == nil)
    }

    @Test(arguments: LinuxKeyboardLayout.allCases)
    func theCharacterOfAKeyCodeIsTheInverseOfTheKeyCode(layout: LinuxKeyboardLayout) {
        for code in UInt16(1)...248 {
            guard let character = layout.character(forKeyCode: code) else { continue }
            #expect(layout.code(for: character) == code)
        }
    }
}
