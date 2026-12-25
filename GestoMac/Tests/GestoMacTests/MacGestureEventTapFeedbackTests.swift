import GestoCore
import Testing

private func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, t: Double = 0) -> PointerEvent {
    PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Right-going stroke from (100, 100) to (300, 100): down, drags, up.
private func rightStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100 + Double(index) * 20, 100, t: Double(index) * 0.008))
    }
    events.append(event(.up, 300, 100, t: 0.08))
    return events
}

/// Collects the gestures the tap delivers, on the main actor.
@MainActor
private final class DeliveryLog {
    var gestures: [Gesture] = []
}

@MainActor
@Suite("Event tap feedback")
struct MacGestureEventTapFeedbackTests {
    private func makeTap(presenter: RecordingFeedbackPresenter, log: DeliveryLog) -> MacGestureEventTap {
        MacGestureEventTap(feedback: presenter, isGestureDialogFrontmost: { _ in false }) { gesture in log.gestures.append(gesture) }
    }

    @Test func strokeSendsUpdatesThenRecognizedEnd() throws {
        let presenter = RecordingFeedbackPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        for event in rightStroke() { _ = tap.process(event) }

        let first = try #require(presenter.received.first)
        guard case .update(let update) = first else {
            Issue.record("first feedback is not an update: \(first)")
            return
        }
        #expect(update.isFirst == true)
        #expect(presenter.received.last == .end(.recognized(Gesture(.right))))
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func toleranceChangeReachesTheTracker() {
        let presenter = RecordingFeedbackPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        func shortStroke() {
            _ = tap.process(event(.down, 100, 100))
            _ = tap.process(event(.dragged, 130, 100, t: 0.008))
            _ = tap.process(event(.up, 130, 100, t: 0.016))
        }
        // 30 points are a gesture with the default segment length of 20 ...
        shortStroke()
        #expect(log.gestures == [Gesture(.right)])
        // ... and a plain click once the tolerance is 40 (issue #177).
        tap.setRecognizerConfiguration(RecognizerConfiguration(minimumSegmentLength: 40))
        shortStroke()
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func plainClickSendsNothing() {
        let presenter = RecordingFeedbackPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        _ = tap.process(event(.down, 100, 100))
        _ = tap.process(event(.up, 102, 101))
        #expect(presenter.received.isEmpty)
        #expect(log.gestures.isEmpty)
    }

    @Test func recoveryMidStrokeEndsFeedbackAsDiscarded() {
        let presenter = RecordingFeedbackPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        _ = tap.process(event(.down, 100, 100))
        _ = tap.process(event(.dragged, 200, 100))
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(presenter.received.last == .end(.discarded))
    }

    @Test func stopWhileNotRunningSendsNothing() {
        let presenter = RecordingFeedbackPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        tap.stop()
        #expect(presenter.received.isEmpty)
    }

    @Test func tapWithoutPresenterStillDelivers() {
        let log = DeliveryLog()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }) { gesture in log.gestures.append(gesture) }
        for event in rightStroke() { _ = tap.process(event) }
        #expect(log.gestures == [Gesture(.right)])
    }

    #if DEBUG
    @Test func feedbackStillSentWhileRecording() {
        let presenter = RecordingFeedbackPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        tap.startRecording { _, _ in }
        for event in rightStroke() { _ = tap.process(event) }
        #expect(presenter.received.last == .end(.recognized(Gesture(.right))))
        #expect(log.gestures.isEmpty)
        _ = tap.stopRecording()
    }

    @Test func stopRecordingMidStrokeEndsFeedback() {
        let presenter = RecordingFeedbackPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        tap.startRecording { _, _ in }
        _ = tap.process(event(.down, 100, 100))
        _ = tap.process(event(.dragged, 200, 100))
        _ = tap.stopRecording()
        #expect(presenter.received.last == .end(.discarded))
    }
    #endif
}
