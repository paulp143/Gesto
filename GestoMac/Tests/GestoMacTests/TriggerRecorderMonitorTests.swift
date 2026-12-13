import AppKit
import Carbon.HIToolbox
import GestoCore
import Testing

@testable import GestoCore

/// Maps AppKit events to recorder inputs (issue #281).
@Suite("Trigger recorder monitor")
struct TriggerRecorderMonitorTests {
    private func input(
        _ type: NSEvent.EventType,
        button: Int = 0,
        keyCode: UInt16 = 0,
        flags: NSEvent.ModifierFlags = [],
        character: Character? = nil,
        isRepeat: Bool = false
    ) -> TriggerRecorder.Input? {
        TriggerRecorderMonitor.input(
            type: type,
            buttonNumber: button,
            keyCode: keyCode,
            modifierFlags: flags,
            character: character,
            isRepeat: isRepeat
        )
    }

    @Test func mouseDownsAreButtonsWithTheirModifiers() {
        #expect(input(.leftMouseDown, flags: [.control]) == .pointerDown(.primary, modifiers: [.control]))
        #expect(input(.rightMouseDown) == .pointerDown(.secondary, modifiers: []))
        #expect(input(.otherMouseDown, button: 2, flags: [.option, .command]) == .pointerDown(.middle, modifiers: [.option, .command]))
        #expect(input(.otherMouseDown, button: 3) == .pointerDown(.other(3), modifiers: []))
    }

    @Test func keyDownIsAKeyAndEscapeCancels() throws {
        let f13 = try #require(TriggerKey(code: UInt16(kVK_F13), label: "F13"))
        #expect(input(.keyDown, keyCode: UInt16(kVK_F13), flags: [.shift]) == .keyDown(f13, modifiers: [.shift], isCancelKey: false))
        #expect(input(.keyDown, keyCode: UInt16(kVK_Escape)) != nil)
        if case .keyDown(_, _, let isCancelKey)? = input(.keyDown, keyCode: UInt16(kVK_Escape)) {
            #expect(isCancelKey)
        } else {
            Issue.record("Escape is not a key-down input")
        }
    }

    @Test func repeatsAndOtherEventsGiveNoInput() {
        #expect(input(.keyDown, keyCode: UInt16(kVK_F13), isRepeat: true) == nil)
        #expect(input(.mouseMoved) == nil)
    }

    @Test func flagsChangedGivesTheModifierSet() {
        #expect(input(.flagsChanged, flags: [.control, .option]) == .modifiersChanged([.control, .option]))
        #expect(input(.flagsChanged) == .modifiersChanged([]))
    }
}
