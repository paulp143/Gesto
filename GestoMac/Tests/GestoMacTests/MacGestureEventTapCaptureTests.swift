import GestoCore
import Testing

@MainActor
private final class CaptureLog {
    var captures: [GestureCapture] = []
    var gestures: [Gesture] = []
}

/// The one-shot gesture capture of the tap (issue #25).
@MainActor
@Suite("Event tap gesture capture")
struct MacGestureEventTapCaptureTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    private func makeTap(
        log: CaptureLog,
        presenter: RecordingAppMenuPresenter = RecordingAppMenuPresenter(),
        apps: MenuSlots<LauncherApp>? = nil
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            menu: AppMenuTracker(apps: apps ?? MenuSlots([.up: safari])),
            menuPresenter: presenter,
            opensMenu: { $0 == Gesture(.down) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { log.gestures.append($0) }
        )
    }

    private func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, t: Double = 0) -> PointerEvent {
        PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
    }

    /// A stroke along `points`; returns the decision of its `up`.
    @discardableResult
    private func stroke(_ tap: MacGestureEventTap, _ points: [(Double, Double)]) -> StrokeDecision {
        var decision = StrokeDecision.passThrough
        for (index, point) in points.enumerated() {
            let phase: PointerEvent.Phase = index == 0 ? .down : (index == points.count - 1 ? .up : .dragged)
            decision = tap.process(event(phase, point.0, point.1, t: Double(index) * 0.01))
        }
        return decision
    }

    private let rightStroke: [(Double, Double)] = [(100, 100), (150, 100), (200, 100), (300, 100)]
    private let downStroke: [(Double, Double)] = [(100, 100), (100, 150), (100, 200), (100, 300)]

    @Test func aStrokeWhileCapturingGoesToTheHandlerAndNotToOnGesture() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        #expect(tap.isCapturing)
        let decision = stroke(tap, rightStroke)
        #expect(decision == .suppress)
        #expect(log.captures == [.gesture(Gesture(.right))])
        #expect(log.gestures.isEmpty)
        #expect(!tap.isCapturing)
    }

    @Test func theCaptureIsOneShot() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        stroke(tap, rightStroke)
        stroke(tap, rightStroke)
        #expect(log.captures.count == 1)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func aClickIsCapturedAndNotReplayed() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        let decision = stroke(tap, [(100, 100), (100, 100)])
        #expect(log.captures == [.click])
        #expect(decision == .suppress)
    }

    @Test func anOverflowIsCaptured() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        var points: [(Double, Double)] = [(100, 100)]
        var x = 100.0
        var y = 100.0
        for index in 0..<9 {
            if index % 2 == 0 { x += index % 4 == 0 ? 100 : -100 } else { y += index % 4 == 1 ? 100 : -100 }
            points.append((x, y))
        }
        points.append((x, y))
        stroke(tap, points)
        #expect(log.captures == [.overflow])
        #expect(log.gestures.isEmpty)
    }

    @Test func theMenuGestureDoesNotOpenTheMenuWhileCapturing() {
        let log = CaptureLog()
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(log: log, presenter: presenter)
        tap.beginCapture { log.captures.append($0) }
        stroke(tap, downStroke)
        #expect(log.captures == [.gesture(Gesture(.down))])
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.isEmpty)
    }

    @Test func beginningACaptureClosesAnOpenMenu() {
        let log = CaptureLog()
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(log: log, presenter: presenter)
        stroke(tap, downStroke)
        #expect(tap.isMenuOpen)
        tap.beginCapture { log.captures.append($0) }
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.last == .hide)
    }

    @Test func cancellingMeansNoCallAndNormalDelivery() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        tap.cancelCapture()
        #expect(!tap.isCapturing)
        stroke(tap, rightStroke)
        #expect(log.captures.isEmpty)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func aNewCaptureReplacesAPendingOneSilently() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        var firstCalls = 0
        tap.beginCapture { _ in firstCalls += 1 }
        tap.beginCapture { log.captures.append($0) }
        stroke(tap, rightStroke)
        #expect(firstCalls == 0)
        #expect(log.captures == [.gesture(Gesture(.right))])
    }

    @Test func stoppingWhileCapturingInterruptsExactlyOnce() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        tap.stop()
        tap.stop()
        #expect(log.captures == [.interrupted])
        #expect(!tap.isCapturing)
    }

    @Test func dragsAndDownsDoNotEndTheCapture() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        _ = tap.process(event(.down, 100, 100))
        _ = tap.process(event(.dragged, 200, 100))
        #expect(log.captures.isEmpty)
        #expect(tap.isCapturing)
    }

    @Test func aTapThatIsNotRunningCannotCapture() {
        #expect(!makeTap(log: CaptureLog()).canCapture)
    }

    #if DEBUG
    @Test func startingAFixtureRecordingInterruptsACapture() {
        let log = CaptureLog()
        let tap = makeTap(log: log)
        tap.beginCapture { log.captures.append($0) }
        tap.startRecording { _, _ in }
        #expect(log.captures == [.interrupted])
        #expect(!tap.isCapturing)
        #expect(!tap.canCapture)
        _ = tap.stopRecording()
    }
    #endif
}
