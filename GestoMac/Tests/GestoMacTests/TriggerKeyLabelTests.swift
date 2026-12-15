import Carbon.HIToolbox
import Testing

@testable import GestoCore

/// Labels and typing-key rules of the trigger key (issue #281).
@Suite("Trigger key labels")
struct TriggerKeyLabelTests {
    @Test func functionKeysAreNamed() {
        #expect(TriggerKeyLabel.label(keyCode: UInt16(kVK_F13), character: nil) == "F13")
        #expect(TriggerKeyLabel.label(keyCode: UInt16(kVK_F1), character: nil) == "F1")
    }

    @Test func letterUsesTheLayoutCharacterInUppercase() {
        #expect(TriggerKeyLabel.label(keyCode: UInt16(kVK_ANSI_A), character: "a") == "A")
    }

    @Test func unknownKeyFallsBackToItsCode() {
        #expect(TriggerKeyLabel.label(keyCode: 999, character: nil) == "Taste 999")
    }

    @Test func typingKeysAreTheLayoutKeysAndTheFourEditingKeys() {
        #expect(TriggerKeyLabel.isTypingKey(UInt16(kVK_ANSI_A)))
        #expect(TriggerKeyLabel.isTypingKey(UInt16(kVK_ANSI_Semicolon)))
        #expect(TriggerKeyLabel.isTypingKey(UInt16(kVK_Return)))
        #expect(TriggerKeyLabel.isTypingKey(UInt16(kVK_Space)))
        #expect(!TriggerKeyLabel.isTypingKey(UInt16(kVK_F13)))
        #expect(!TriggerKeyLabel.isTypingKey(UInt16(kVK_Escape)))
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(TriggerKeyLabel.label(keyCode: UInt16(kVK_Space), character: nil) == "Space")
            #expect(TriggerKeyLabel.label(keyCode: 999, character: nil) == "Key 999")
        }
    }
}
