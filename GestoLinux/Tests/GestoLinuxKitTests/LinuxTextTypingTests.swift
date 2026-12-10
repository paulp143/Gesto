import Testing
@testable import GestoLinuxKit

@Suite("LinuxTextTyping")
struct LinuxTextTypingTests {
    private static let shift = LinuxKeyCode.leftShift
    private static let altGr = LinuxKeyCode.rightAlt

    private static func stroke(_ key: UInt16, _ modifiers: [UInt16] = []) -> LinuxKeyStroke {
        LinuxKeyStroke(key: key, modifiers: modifiers)
    }

    @Test func usTextWithACapitalAndABang() {
        #expect(LinuxTextTyping.strokes(for: "Hi!", layout: .us) == [Self.stroke(35, [Self.shift]), Self.stroke(23), Self.stroke(2, [Self.shift])])
    }

    @Test func germanSwapsYAndZ() {
        #expect(LinuxTextTyping.strokes(for: "zy", layout: .german) == [Self.stroke(21), Self.stroke(44)])
        #expect(LinuxTextTyping.strokes(for: "zy", layout: .us) == [Self.stroke(44), Self.stroke(21)])
    }

    @Test func germanUmlautsAndAltGr() {
        #expect(LinuxTextTyping.strokes(for: "Ä@ß", layout: .german) == [Self.stroke(40, [Self.shift]), Self.stroke(16, [Self.altGr]), Self.stroke(12)])
    }

    @Test func aDecomposedUmlautIsTypedLikeTheComposedOne() {
        // "a" + combining diaeresis is the same Character as "ä", so it must give the same single stroke.
        #expect(LinuxTextTyping.strokes(for: "a\u{0308}", layout: .german) == [Self.stroke(40)])
        #expect(LinuxTextTyping.strokes(for: "a\u{0308}", layout: .german) == LinuxTextTyping.strokes(for: "ä", layout: .german))
    }

    @Test func aDeadKeyMakesTheWholeTextNil() {
        #expect(LinuxTextTyping.strokes(for: "^", layout: .german) == nil)
        #expect(LinuxTextTyping.strokes(for: "a´", layout: .german) == nil)
        #expect(LinuxTextTyping.strokes(for: "`", layout: .german) == nil)
    }

    @Test func charactersWithoutAKeyMakeTheWholeTextNil() {
        for layout in LinuxKeyboardLayout.allCases {
            #expect(LinuxTextTyping.strokes(for: "é", layout: layout) == nil)
            #expect(LinuxTextTyping.strokes(for: "abc😀", layout: layout) == nil)
        }
    }

    @Test func emptyTextIsNil() {
        #expect(LinuxTextTyping.strokes(for: "", layout: .us) == nil)
    }

    @Test func aSpaceIsTheSpaceKey() {
        #expect(LinuxTextTyping.strokes(for: "a b", layout: .us)?[1] == Self.stroke(57))
        #expect(LinuxTextTyping.strokes(for: " ", layout: .german) == [Self.stroke(57)])
    }

    @Test(arguments: LinuxKeyboardLayout.allCases)
    func everyDigitHasItsRowKey(layout: LinuxKeyboardLayout) {
        let expected: [Character: UInt16] = ["1": 2, "2": 3, "3": 4, "4": 5, "5": 6, "6": 7, "7": 8, "8": 9, "9": 10, "0": 11]
        for (digit, code) in expected {
            #expect(LinuxTextTyping.stroke(for: digit, layout: layout) == Self.stroke(code), "\(digit)")
        }
    }

    @Test func germanPunctuation() {
        #expect(LinuxTextTyping.strokes(for: "+*~#'", layout: .german) == [
            Self.stroke(27), Self.stroke(27, [Self.shift]), Self.stroke(27, [Self.altGr]), Self.stroke(43), Self.stroke(43, [Self.shift]),
        ])
        #expect(LinuxTextTyping.strokes(for: "<>|", layout: .german) == [
            Self.stroke(86), Self.stroke(86, [Self.shift]), Self.stroke(86, [Self.altGr]),
        ])
        #expect(LinuxTextTyping.strokes(for: "[]{}\\", layout: .german) == [
            Self.stroke(9, [Self.altGr]), Self.stroke(10, [Self.altGr]), Self.stroke(8, [Self.altGr]), Self.stroke(11, [Self.altGr]), Self.stroke(12, [Self.altGr]),
        ])
        #expect(LinuxTextTyping.strokes(for: "-_.:,;", layout: .german) == [
            Self.stroke(53), Self.stroke(53, [Self.shift]), Self.stroke(52), Self.stroke(52, [Self.shift]), Self.stroke(51), Self.stroke(51, [Self.shift]),
        ])
    }

    @Test func usPunctuation() {
        #expect(LinuxTextTyping.strokes(for: "\"|~", layout: .us) == [Self.stroke(40, [Self.shift]), Self.stroke(43, [Self.shift]), Self.stroke(41, [Self.shift])])
        #expect(LinuxTextTyping.strokes(for: "?/", layout: .us) == [Self.stroke(53, [Self.shift]), Self.stroke(53)])
    }

    @Test func germanShiftedDigits() {
        #expect(LinuxTextTyping.strokes(for: "!\"§$%&/()=?", layout: .german)?.map(\.key) == [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
        #expect(LinuxTextTyping.strokes(for: "!\"§$%&/()=?", layout: .german)?.allSatisfy { $0.modifiers == [Self.shift] } == true)
    }

    @Test func everyLetterHasAStrokeOnBothLayouts() {
        for layout in LinuxKeyboardLayout.allCases {
            for scalar in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" {
                #expect(LinuxTextTyping.stroke(for: scalar, layout: layout) != nil, "\(scalar)")
            }
        }
    }
}
