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
        let tap = MacGestureEventTap(onGesture: { _ in })
        controller.attach(tap)
        // Not started: it cannot capture.
        #expect(!controller.beginCapture { _ in })
    }
}
