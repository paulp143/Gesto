import CoreGraphics
import GestoCore
import Testing

@MainActor
private final class DialogLog {
    var isFront = true
    var askedPoints: [GesturePoint] = []
    var gestures: [Gesture] = []
    var captures: [GestureCapture] = []
    var presses = 0
    var withoutGesture = 0
}

private let f13KeyCode: Int64 = 105

/// The tap while the gesture dialog is in front: presses there belong to the dialog and start no gesture.
@MainActor
@Suite("Event tap gesture dialog")
struct MacGestureEventTapDialogTests {
    private func makeTap(_ log: DialogLog, trigger: GestureTrigger = .secondaryButtonDrag) -> MacGestureEventTap {
        MacGestureEventTap(
            trigger: trigger,
            strokeTapDriver: StrokeTapDriver(
                install: { _, _ in NSObject() }, setEnabled: { _, _ in }, remove: { _ in }
            ),
            isGestureDialogFrontmost: { point in
                log.askedPoints.append(point)
                return log.isFront
            },
            onTriggerPress: { log.presses += 1 },
            onStrokeWithoutGesture: { log.withoutGesture += 1 },
            onGesture: { log.gestures.append($0) }
        )
    }

    private func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, t: Double) -> PointerEvent {
        PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
    }

    private func drawDown(_ tap: MacGestureEventTap) -> [StrokeDecision] {
        [
            tap.process(event(.down, 100, 100, t: 0)),
            tap.process(event(.dragged, 100, 200, t: 0.01)),
            tap.process(event(.up, 100, 300, t: 0.02)),
        ]
    }

    @Test func aStrokeInTheDialogPassesThroughWithoutAGesture() {
        let log = DialogLog()
        let tap = makeTap(log)
        #expect(drawDown(tap) == [.passThrough, .passThrough, .passThrough])
        #expect(log.gestures.isEmpty)
        #expect(log.askedPoints == [GesturePoint(x: 100, y: 100, timestamp: 0)])
        // The press still ends a pending quit confirmation.
        #expect(log.withoutGesture == 1)
    }

    @Test func aClickInTheDialogIsNotReplayed() {
        let log = DialogLog()
        let tap = makeTap(log)
        #expect(tap.process(event(.down, 100, 100, t: 0)) == .passThrough)
        #expect(tap.process(event(.up, 100, 100, t: 0.01)) == .passThrough)
    }

    @Test func theFirstStrokeAfterTheDialogIsAGestureAgain() {
        let log = DialogLog()
        let tap = makeTap(log)
        _ = drawDown(tap)
        log.isFront = false
        _ = drawDown(tap)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func aStrokeThatRunsWhileTheDialogOpensEndsNormally() {
        let log = DialogLog()
        log.isFront = false
        let tap = makeTap(log)
        _ = tap.process(event(.down, 100, 100, t: 0))
        log.isFront = true
        _ = tap.process(event(.dragged, 100, 200, t: 0.01))
        _ = tap.process(event(.up, 100, 300, t: 0.02))
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func aCaptureKeepsItsPriority() {
        let log = DialogLog()
        let tap = makeTap(log)
        tap.beginCapture { log.captures.append($0) }
        _ = drawDown(tap)
        #expect(log.captures == [.gesture(Gesture(.down))])
    }

    @Test func aKeyTriggerPassesThroughInTheDialog() {
        let log = DialogLog()
        let tap = makeTap(log, trigger: GestureTrigger(key: TriggerKey(code: 105, label: "F13")!))
        let location = CGPoint(x: 40, y: 50)
        let down = tap.processKeyEvent(
            type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: location, timestamp: 0
        )
        let up = tap.processKeyEvent(
            type: .keyUp, keyCode: f13KeyCode, flags: [], isRepeat: false, location: location, timestamp: 1
        )
        #expect(!down.drop && !up.drop)
        #expect(up.replayPoint == nil)
        #expect(log.presses == 0)
        #expect(log.askedPoints.first == GesturePoint(x: 40, y: 50, timestamp: 0))
        #expect(!tap.isStrokeTapEnabled)
    }

    @Test func modifiersStillHeldWhenTheDialogClosesStartTheNextGestureNormally() throws {
        let log = DialogLog()
        let tap = makeTap(log, trigger: try #require(GestureTrigger(holding: [.control])))
        func modifiers(_ flags: CGEventFlags, at time: CGEventTimestamp) {
            _ = tap.processKeyEvent(
                type: .flagsChanged, keyCode: 0, flags: flags, isRepeat: false, location: .zero, timestamp: time
            )
        }
        modifiers([.maskControl], at: 0)
        #expect(log.presses == 0)
        log.isFront = false
        modifiers([], at: 1)
        #expect(log.presses == 0)
        modifiers([.maskControl], at: 2)
        #expect(log.presses == 1)
        #expect(tap.isStrokeTapEnabled)
    }

    @Test func aBlockedKeyPressCancelsAPendingQuitConfirmationLikeAPointerPress() {
        let log = DialogLog()
        let tap = makeTap(log, trigger: GestureTrigger(key: TriggerKey(code: 105, label: "F13")!))
        let down = tap.processKeyEvent(
            type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: 0
        )
        #expect(!down.drop)
        #expect(log.withoutGesture == 1)
        let repeated = tap.processKeyEvent(
            type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: true, location: .zero, timestamp: 1
        )
        let up = tap.processKeyEvent(
            type: .keyUp, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: 2
        )
        #expect(!repeated.drop && !up.drop)
        #expect(log.withoutGesture == 1)
    }
}
