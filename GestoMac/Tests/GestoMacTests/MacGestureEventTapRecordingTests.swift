#if DEBUG
import GestoCore
import Testing

/// Collects what the tap delivers and the recording progress, on the main actor.
@MainActor
private final class TapLog {
    var gestures: [Gesture] = []
    var progress: [[Int]] = []
}

private func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, t: Double = 0) -> PointerEvent {
    PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Right-going secondary-button stroke: down, drags, up.
private func rightStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100 + Double(index) * 20, 100, t: Double(index) * 0.008))
    }
    events.append(event(.up, 300, 100, t: 0.08))
    return events
}

@MainActor
@Suite("Event tap recording")
struct MacGestureEventTapRecordingTests {
    private func makeTap(_ log: TapLog) -> MacGestureEventTap {
        MacGestureEventTap(isGestureDialogFrontmost: { _ in false }) { gesture in log.gestures.append(gesture) }
    }

    @discardableResult
    private func feed(_ events: [PointerEvent], into tap: MacGestureEventTap) -> StrokeDecision {
        var last: StrokeDecision = .passThrough
        for event in events { last = tap.process(event) }
        return last
    }

    @Test func deliversGestureWhenNotRecording() {
        let log = TapLog()
        let tap = makeTap(log)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func doesNotDeliverGestureWhileRecording() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { count, full in log.progress.append([count, full ? 1 : 0]) }
        let decision = feed(rightStroke(), into: tap)
        #expect(decision == .deliver(Gesture(.right)))
        #expect(log.gestures.isEmpty)
        #expect(log.progress == [[1, 0]])
    }

    @Test func returnsReplayClickWhileRecording() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { count, full in log.progress.append([count, full ? 1 : 0]) }
        let decision = feed([event(.down, 100, 100), event(.up, 100, 100)], into: tap)
        #expect(decision == .replayClick(at: GesturePoint(x: 100, y: 100, timestamp: 0)))
        #expect(log.progress.isEmpty)
    }

    @Test func stopRecordingReturnsStrokesAndRestoresDelivery() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { _, _ in }
        feed(rightStroke(), into: tap)
        let strokes = tap.stopRecording()
        #expect(strokes.count == 1)
        #expect(!tap.isRecording)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func stopRecordingDuringActiveStrokeDoesNotFireAnAction() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { _, _ in }
        feed([event(.down, 100, 100), event(.dragged, 200, 100)], into: tap)
        #expect(tap.stopRecording().isEmpty)
        feed([event(.dragged, 250, 100), event(.up, 300, 100)], into: tap)
        #expect(log.gestures.isEmpty)
    }

    @Test func isNotRecordingByDefault() {
        #expect(!makeTap(TapLog()).isRecording)
    }

    @Test func disabledTapDiscardsRecordedStroke() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { _, _ in }
        feed([event(.down, 100, 100), event(.dragged, 150, 100), event(.dragged, 200, 100)], into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        feed([event(.up, 300, 100)], into: tap)
        #expect(tap.stopRecording().isEmpty)
    }

    /// Recovery mid-stroke, then the lost up arrives. Nothing is committed and no progress is
    /// reported. Note: the up is `.passThrough` and does not end the recorder's stroke, so this
    /// also passes without `recorder?.cancelStroke()`. `disabledTapDiscardsRecordedStroke`
    /// covers the same outcome; the recorder reset itself is not observable through the tap.
    @Test func recoveryDuringRecordedStrokeCommitsNothing() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { count, full in log.progress.append([count, full ? 1 : 0]) }
        feed([event(.down, 0, 0), event(.dragged, 50, 0)], into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(tap.process(event(.up, 300, 100)) == .passThrough)
        #expect(tap.stopRecording().isEmpty)
        #expect(log.progress.isEmpty)
        #expect(log.gestures.isEmpty)
    }

    @Test func downDuringRecordedStrokeRecordsOnlyNewStroke() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { _, _ in }
        feed([event(.down, 0, 0), event(.dragged, 50, 0)], into: tap)
        feed(rightStroke(), into: tap)
        let strokes = tap.stopRecording()
        #expect(strokes.count == 1)
        #expect(strokes.first?.first == GesturePoint(x: 100, y: 100, timestamp: 0))
        #expect(strokes.first?.count == 11)
    }
}
#endif
