import Testing
@testable import GestoCore

/// The recording of a new trigger (issue #279): the next button, key or modifier set the user presses.
@Suite("Trigger recorder")
struct TriggerRecorderTests {
    private func key(_ code: UInt16 = 105, _ label: String = "F13") -> TriggerKey? {
        TriggerKey(code: code, label: label)
    }

    @Test func sideButtonIsRecorded() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.pointerDown(.other(3), modifiers: [])) == .recorded(GestureTrigger(button: .other(3))!))
    }

    @Test func modifiersPlusButtonIsRecorded() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.pointerDown(.middle, modifiers: [.option, .command]))
            == .recorded(GestureTrigger(button: .middle, modifiers: [.option, .command])!))
    }

    @Test func plainLeftIsRejected() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.pointerDown(.primary, modifiers: [])) == .rejected(.plainPrimaryButton))
    }

    @Test func modifiersPlusLeftIsRecorded() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.pointerDown(.primary, modifiers: [.control]))
            == .recorded(GestureTrigger(button: .primary, modifiers: [.control])!))
    }

    @Test func keyIsRecordedWithModifiers() throws {
        var recorder = TriggerRecorder()
        let triggerKey = try #require(key())
        #expect(recorder.handle(.keyDown(triggerKey, modifiers: [.shift], isCancelKey: false))
            == .recorded(GestureTrigger(key: triggerKey, modifiers: [.shift])))
    }

    @Test func escapeCancels() throws {
        var recorder = TriggerRecorder()
        let escape = try #require(TriggerKey(code: 53, label: "Esc"))
        #expect(recorder.handle(.keyDown(escape, modifiers: [], isCancelKey: true)) == .cancelled)
    }

    @Test func nilKeyIsUnsupported() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.keyDown(nil, modifiers: [], isCancelKey: false)) == .rejected(.unsupportedKey))
    }

    @Test func modifierOnlyRecordsPeakOnFullRelease() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.modifiersChanged([.control])) == .recording)
        #expect(recorder.handle(.modifiersChanged([.control, .option])) == .recording)
        #expect(recorder.handle(.modifiersChanged([.control])) == .recording)
        #expect(recorder.handle(.modifiersChanged([])) == .recorded(GestureTrigger(holding: [.control, .option])!))
    }

    @Test func modifierThenButtonRecordsButton() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.modifiersChanged([.option])) == .recording)
        #expect(recorder.handle(.pointerDown(.secondary, modifiers: [.option]))
            == .recorded(GestureTrigger(button: .secondary, modifiers: [.option])!))
    }

    @Test func releasingWithoutPressStaysRecording() {
        var recorder = TriggerRecorder()
        #expect(recorder.handle(.modifiersChanged([])) == .recording)
    }
}
