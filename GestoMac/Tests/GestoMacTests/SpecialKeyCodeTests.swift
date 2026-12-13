import Carbon.HIToolbox
import CoreGraphics
import GestoCore
import Testing

@Suite("Special key codes")
struct SpecialKeyCodeTests {
    /// Carbon virtual key codes from `HIToolbox/Events.h`, independent of the keyboard layout.
    private static let expectedCodes: [SpecialKey: Int] = [
        .leftArrow: kVK_LeftArrow,
        .rightArrow: kVK_RightArrow,
        .upArrow: kVK_UpArrow,
        .downArrow: kVK_DownArrow,
        .tab: kVK_Tab,
        .space: kVK_Space,
        .escape: kVK_Escape,
        .pageUp: kVK_PageUp,
        .pageDown: kVK_PageDown,
        .home: kVK_Home,
        .end: kVK_End,
        .backspace: kVK_Delete,
    ]

    @Test(arguments: SpecialKey.allCases)
    func keyCodesMatchCarbonConstants(key: SpecialKey) {
        #expect(Self.expectedCodes[key] == Int(SpecialKeyCode.keyCode(for: key)))
    }

    @Test func reverseMappingRoundTrips() {
        for key in SpecialKey.allCases {
            #expect(SpecialKeyCode.specialKey(forKeyCode: SpecialKeyCode.keyCode(for: key)) == key)
        }
    }

    @Test func otherCodesAreNotSpecial() {
        // Return, forward delete, keypad Enter, keypad 1 and F1.
        let codes: [UInt16] = [0, 36, 117, 76, 83, 122]
        for code in codes {
            #expect(SpecialKeyCode.specialKey(forKeyCode: code) == nil, "code \(code) should not be special")
        }
    }

    @Test func glyphsAreFixed() {
        #expect(SpecialKeyCode.glyph(for: .leftArrow) == "←")
        #expect(SpecialKeyCode.glyph(for: .rightArrow) == "→")
        #expect(SpecialKeyCode.glyph(for: .upArrow) == "↑")
        #expect(SpecialKeyCode.glyph(for: .downArrow) == "↓")
        #expect(SpecialKeyCode.glyph(for: .tab) == "⇥")
        #expect(SpecialKeyCode.glyph(for: .space) == "␣")
        #expect(SpecialKeyCode.glyph(for: .escape) == "⎋")
        #expect(SpecialKeyCode.glyph(for: .pageUp) == "⇞")
        #expect(SpecialKeyCode.glyph(for: .pageDown) == "⇟")
        #expect(SpecialKeyCode.glyph(for: .home) == "↖")
        #expect(SpecialKeyCode.glyph(for: .end) == "↘")
        #expect(SpecialKeyCode.glyph(for: .backspace) == "⌫")
    }

    @Test func implicitFlagsPerGroup() {
        for key in [SpecialKey.leftArrow, .rightArrow, .upArrow, .downArrow] {
            #expect(SpecialKeyCode.implicitFlags(for: key) == [.maskNumericPad, .maskSecondaryFn])
        }
        for key in [SpecialKey.pageUp, .pageDown, .home, .end] {
            #expect(SpecialKeyCode.implicitFlags(for: key) == [.maskSecondaryFn])
        }
        for key in [SpecialKey.tab, .space, .escape, .backspace] {
            #expect(SpecialKeyCode.implicitFlags(for: key) == [])
        }
    }
}
