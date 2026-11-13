import Carbon.HIToolbox
import CoreGraphics
import GestoCore
import Testing

@Suite("USANSIKeyCode")
struct USANSIKeyCodeTests {
    @Test func everySupportedKeyHasACode() {
        for key in KeyCombination.supportedKeys {
            #expect(USANSIKeyCode.keyCode(for: key) != nil, "\(key) has no key code")
        }
    }

    @Test func codesAreDistinct() {
        let codes = KeyCombination.supportedKeys.compactMap { USANSIKeyCode.keyCode(for: $0) }
        #expect(codes.count == KeyCombination.supportedKeys.count)
        #expect(Set(codes).count == codes.count)
    }

    @Test func spotChecks() {
        #expect(USANSIKeyCode.keyCode(for: "z") == CGKeyCode(kVK_ANSI_Z))
        #expect(USANSIKeyCode.keyCode(for: "w") == CGKeyCode(kVK_ANSI_W))
        #expect(USANSIKeyCode.keyCode(for: "[") == CGKeyCode(kVK_ANSI_LeftBracket))
        #expect(USANSIKeyCode.keyCode(for: ",") == CGKeyCode(kVK_ANSI_Comma))
        #expect(USANSIKeyCode.keyCode(for: "`") == CGKeyCode(kVK_ANSI_Grave))
        #expect(USANSIKeyCode.keyCode(for: "0") == CGKeyCode(kVK_ANSI_0))
    }

    @Test func unsupportedCharactersHaveNoCode() {
        #expect(USANSIKeyCode.keyCode(for: "ö") == nil)
        #expect(USANSIKeyCode.keyCode(for: "R") == nil)
        #expect(USANSIKeyCode.keyCode(for: " ") == nil)
    }
}
