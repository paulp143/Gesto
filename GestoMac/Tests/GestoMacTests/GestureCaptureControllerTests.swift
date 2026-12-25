import GestoCore
import Testing

@MainActor
private final class Received {
    var captures: [GestureCapture] = []
}

@MainActor
@Suite("GestureCaptureController")
struct GestureCaptureControllerTests {
    @Test func withoutASourceNothingIsArmed() {
        let controller = GestureCaptureController()
        #expect(!controller.beginCapture { _ in })
        #expect(!controller.isCapturing)
    }

    @Test func aSourceThatCannotCaptureIsNotArmed() {
        let source = FakeGestureCaptureSource()
        source.canCapture = false
        let controller = GestureCaptureController()
        controller.attach(source)
        #expect(!controller.beginCapture { _ in })
        #expect(source.beginCount == 0)
    }

    @Test func beginningArmsTheSource() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        #expect(controller.beginCapture { _ in })
        #expect(source.beginCount == 1)
        #expect(controller.isCapturing)
    }

    @Test func theCompletionIsDeferredOutOfTheCallback() async {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        let received = Received()
        controller.attach(source)
        _ = controller.beginCapture { received.captures.append($0) }
        source.deliver(.gesture(Gesture(.up)))
        // Not yet: the tap callback must return first.
        #expect(received.captures.isEmpty)
        await Task.yield()
        await Task.yield()
        #expect(received.captures == [.gesture(Gesture(.up))])
    }

    @Test func cancellingForwardsAndTheCompletionNeverRuns() async {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        let received = Received()
        controller.attach(source)
        _ = controller.beginCapture { received.captures.append($0) }
        controller.cancelCapture()
        #expect(source.cancelCount == 1)
        #expect(!controller.isCapturing)
        source.deliver(.click)
        await Task.yield()
        await Task.yield()
        #expect(received.captures.isEmpty)
    }

    @Test func theSourceIsHeldWeakly() {
        let controller = GestureCaptureController()
        var source: FakeGestureCaptureSource? = FakeGestureCaptureSource()
        controller.attach(source!)
        source = nil
        #expect(!controller.isCapturing)
        #expect(!controller.beginCapture { _ in })
    }

    @Test func theTapConformsToTheSource() {
        // The real tap is accepted wherever a source is expected.
        let controller = GestureCaptureController()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
        controller.attach(tap)
        // Not started: it cannot capture.
        #expect(!controller.beginCapture { _ in })
    }

    @Test func defaultOwnerIsSettings() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture { _ in }
        #expect(controller.owner == .settings)
        #expect(controller.activeHUDLabel == "Aufnahme")
    }

    @Test func tutorialOwnerHasItsOwnLabel() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture(owner: .tutorial) { _ in }
        #expect(controller.owner == .tutorial)
        #expect(controller.activeHUDLabel == "Übung")
    }

    @Test func idleHasNoOwnerOrLabel() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        #expect(controller.owner == nil)
        #expect(controller.activeHUDLabel == nil)
    }

    @Test func anotherOwnerInterruptsThePendingCapture() async {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        let settingsReceived = Received()
        controller.attach(source)
        _ = controller.beginCapture { settingsReceived.captures.append($0) }
        _ = controller.beginCapture(owner: .tutorial) { _ in }
        await settle()
        #expect(settingsReceived.captures == [.interrupted])
        #expect(controller.owner == .tutorial)
        #expect(source.cancelCount == 0)
        #expect(source.beginCount == 2)
    }

    @Test func sameOwnerReplacesSilently() async {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        let first = Received()
        let second = Received()
        controller.attach(source)
        _ = controller.beginCapture { first.captures.append($0) }
        _ = controller.beginCapture { second.captures.append($0) }
        source.deliver(.click)
        await settle()
        #expect(first.captures.isEmpty)
        #expect(second.captures == [.click])
    }

    @Test func cancelByAnotherOwnerIsIgnored() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture(owner: .tutorial) { _ in }
        controller.cancelCapture(owner: .settings)
        #expect(source.cancelCount == 0)
        #expect(controller.isCapturing)
        #expect(controller.owner == .tutorial)
    }

    @Test func cancelByTheOwnOwnerForwardsAndNeverCompletes() async {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        let received = Received()
        controller.attach(source)
        _ = controller.beginCapture(owner: .tutorial) { received.captures.append($0) }
        controller.cancelCapture(owner: .tutorial)
        #expect(source.cancelCount == 1)
        source.deliver(.click)
        await settle()
        #expect(received.captures.isEmpty)
    }

    @Test func deliveryClearsTheOwner() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture(owner: .tutorial) { _ in }
        source.deliver(.gesture(Gesture(.up)))
        #expect(controller.owner == nil)
    }
    @Test func closingTheSettingsWindowCancelsASettingsCapture() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture(owner: .settings) { _ in }
        controller.settingsWindowPresenceChanged(isOpen: false)
        #expect(!source.isCapturing)
        #expect(source.cancelCount == 1)
    }

    @Test func closingTheSettingsWindowKeepsATutorialCapture() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture(owner: .tutorial) { _ in }
        controller.settingsWindowPresenceChanged(isOpen: false)
        #expect(source.isCapturing)
        #expect(source.cancelCount == 0)
    }

    @Test func openingTheSettingsWindowCancelsNothing() {
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        _ = controller.beginCapture(owner: .settings) { _ in }
        controller.settingsWindowPresenceChanged(isOpen: true)
        #expect(source.isCapturing)
        #expect(source.cancelCount == 0)
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(GestureCaptureController.hudLabel == "Recording")
            #expect(GestureCaptureController.tutorialHUDLabel == "Practice")
        }
    }
}

/// Lets deferred main-actor completions run.
@MainActor
private func settle() async {
    for _ in 0..<5 {
        await Task.yield()
    }
}
