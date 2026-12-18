import GestoCore
import Testing

private func point(_ x: Double, _ y: Double = 0) -> GesturePoint {
    GesturePoint(x: x, y: y, timestamp: 0)
}

private func update(
    isFirst: Bool = false,
    point: GesturePoint,
    direction: Direction? = nil,
    overflowed: Bool = false
) -> StrokeFeedback {
    .update(StrokeFeedbackUpdate(
        isFirst: isFirst,
        origin: point0,
        point: point,
        addedDirection: direction,
        isOverflowed: overflowed
    ))
}

private let point0 = point(0)

@MainActor
@Suite("Gesture feedback controller")
struct GestureFeedbackControllerTests {
    private func makeController() -> (GestureFeedbackController, RecordingFeedbackSurface, ManualOneShotTimer) {
        let surface = RecordingFeedbackSurface()
        let timer = ManualOneShotTimer()
        return (GestureFeedbackController(surface: surface, timer: timer), surface, timer)
    }

    @Test func firstUpdateStartsStrokeAndShowsFirstArrow() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        #expect(surface.calls == [
            .beginStroke(point0),
            .setTrail([point0, point(20)]),
            .setHUDGesture(Gesture(.right), name: nil),
        ])
        #expect(controller.isStrokeVisible)
    }

    @Test func smallMovementDoesNotRedrawTrail() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.present(update(point: point(21)))
        #expect(surface.calls.isEmpty)
    }

    @Test func directionChangeAppendsArrow() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.present(update(point: point(20, 20), direction: .down))
        #expect(surface.calls.contains(.setHUDGesture(Gesture(.right, .down), name: nil)))
    }

    @Test func overflowShowsTextOnceAndKeepsTrailUpdating() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(update(point: point(20, 20), overflowed: true))
        surface.calls.removeAll()
        controller.present(update(point: point(40, 20), overflowed: true))
        #expect(surface.calls.count == 1)
        if case .setTrail = surface.calls.first {} else { Issue.record("expected setTrail, got \(surface.calls)") }
        #expect(!surface.calls.contains(.setHUDText(GestureFeedbackController.overflowText)))
    }

    @Test func overflowTextAppearsOnce() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(update(point: point(20, 20), overflowed: true))
        controller.present(update(point: point(40, 20), overflowed: true))
        let overflowCalls = surface.calls.filter { $0 == .setHUDText(GestureFeedbackController.overflowText) }
        #expect(overflowCalls.count == 1)
    }

    @Test func recognizedEndShowsGestureAndLingers() {
        let (controller, surface, timer) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.present(.end(.recognized(Gesture(.right))))
        #expect(surface.calls == [.hideTrail, .setHUDGesture(Gesture(.right), name: nil)])
        #expect(timer.pendingDelay == GestureFeedbackController.lingerDuration)
        #expect(!controller.isStrokeVisible)

        surface.calls.removeAll()
        timer.fire()
        #expect(surface.calls == [.hideHUD])
    }

    @Test func discardedEndHidesImmediately() {
        let (controller, surface, timer) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.present(.end(.discarded))
        #expect(surface.calls == [.hideTrail, .hideHUD])
        #expect(timer.cancelCount >= 1)
        #expect(timer.pendingDelay == nil)
    }

    @Test func endWhileIdleDoesNothing() {
        let (controller, surface, timer) = makeController()
        controller.present(.end(.discarded))
        controller.present(.end(.recognized(Gesture(.up))))
        #expect(surface.calls.isEmpty)
        #expect(timer.pendingDelay == nil)
    }

    @Test func newStrokeDuringLingerCancelsItAndRestartsText() {
        let (controller, surface, timer) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.recognized(Gesture(.right))))
        surface.calls.removeAll()
        controller.present(update(isFirst: true, point: point(20, 20), direction: .down))
        #expect(timer.pendingDelay == nil)
        #expect(surface.calls.last == .setHUDGesture(Gesture(.down), name: nil))
    }

    @Test func endLingerHidesTheLingeringHUD() {
        let (controller, surface, timer) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.recognized(Gesture(.right))))
        surface.calls.removeAll()
        controller.endLinger()
        #expect(surface.calls == [.hideHUD])
        #expect(timer.pendingDelay == nil)
        #expect(timer.cancelCount >= 1)
    }

    @Test func endLingerWhileIdleDoesNothing() {
        let (controller, surface, timer) = makeController()
        controller.endLinger()
        #expect(surface.calls.isEmpty)
        #expect(timer.cancelCount == 0)
    }

    @Test func endLingerDuringAStrokeDoesNothing() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.endLinger()
        #expect(!surface.calls.contains(.hideHUD))
        #expect(controller.isStrokeVisible)
    }

    @Test func endLingerAfterTheLingerFiredDoesNothing() {
        let (controller, surface, timer) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.recognized(Gesture(.right))))
        timer.fire()
        surface.calls.removeAll()
        controller.endLinger()
        #expect(surface.calls.isEmpty)
    }

    @Test func endLingerAfterADiscardedEndDoesNothing() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.discarded))
        surface.calls.removeAll()
        controller.endLinger()
        #expect(surface.calls.isEmpty)
    }

    @Test func endLingerTwiceHidesOnce() {
        let (controller, surface, _) = makeController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.recognized(Gesture(.right))))
        surface.calls.removeAll()
        controller.endLinger()
        controller.endLinger()
        #expect(surface.calls == [.hideHUD])
    }

    @Test func updateWithoutFirstFlagStartsStrokeWhenIdle() {
        let (controller, surface, _) = makeController()
        controller.present(update(point: point(20), direction: .right))
        #expect(surface.calls.first == .beginStroke(point0))
        #expect(controller.isStrokeVisible)
    }

    @Test func noneFeedbackDoesNothing() {
        let (controller, surface, _) = makeController()
        controller.present(.none)
        #expect(surface.calls.isEmpty)
    }
}

@MainActor
@Suite("TaskOneShotTimer")
struct TaskOneShotTimerTests {
    @Test func runsActionAfterDelay() async {
        let timer = TaskOneShotTimer()
        await confirmation { confirm in
            timer.schedule(after: .milliseconds(10)) { confirm() }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    @Test func cancelPreventsAction() async {
        let timer = TaskOneShotTimer()
        await confirmation(expectedCount: 0) { confirm in
            timer.schedule(after: .milliseconds(50)) { confirm() }
            timer.cancel()
            try? await Task.sleep(for: .milliseconds(150))
        }
    }

    @Test func secondScheduleReplacesFirst() async {
        let timer = TaskOneShotTimer()
        await confirmation(expectedCount: 1) { confirm in
            timer.schedule(after: .milliseconds(50)) { confirm() }
            timer.schedule(after: .milliseconds(10)) { confirm() }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    @Test func boundGestureShowsActionNameAfterArrows() {
        let surface = RecordingFeedbackSurface()
        let controller = GestureFeedbackController(
            surface: surface,
            timer: ManualOneShotTimer(),
            label: { $0 == Gesture(.right) ? "Vorwärts" : nil }
        )
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        #expect(surface.calls.last == .setHUDGesture(Gesture(.right), name: "Vorwärts"))
    }

    @Test func unboundGestureShowsArrowsOnly() {
        let surface = RecordingFeedbackSurface()
        let controller = GestureFeedbackController(
            surface: surface,
            timer: ManualOneShotTimer(),
            label: { $0 == Gesture(.right) ? "Vorwärts" : nil }
        )
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(update(point: point(20, 20), direction: .down))
        #expect(surface.calls.last == .setHUDGesture(Gesture(.right, .down), name: nil))
    }

    @Test func recognizedEndShowsNameOfFinalGesture() {
        let surface = RecordingFeedbackSurface()
        let controller = GestureFeedbackController(
            surface: surface,
            timer: ManualOneShotTimer(),
            label: { $0 == Gesture(.right) ? "Vorwärts" : nil }
        )
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.present(.end(.recognized(Gesture(.right))))
        #expect(surface.calls.contains(.setHUDGesture(Gesture(.right), name: "Vorwärts")))
    }
}

@MainActor
private final class HintRecorder {
    private(set) var queried: [Gesture] = []
    var lines: [String] = []

    func hints(for gesture: Gesture) -> [String] {
        queried.append(gesture)
        return lines
    }
}

@MainActor
@Suite("Gesture feedback hints")
struct GestureFeedbackHintTests {
    private func makeController(_ recorder: HintRecorder) -> (GestureFeedbackController, RecordingFeedbackSurface) {
        let surface = RecordingFeedbackSurface()
        let controller = GestureFeedbackController(
            surface: surface,
            timer: ManualOneShotTimer(),
            hints: { recorder.hints(for: $0) }
        )
        return (controller, surface)
    }

    @Test func addedDirectionShowsHints() {
        let recorder = HintRecorder()
        recorder.lines = ["→↓ A"]
        let (controller, surface) = makeController(recorder)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        #expect(surface.calls.last == .setHUDGesture(Gesture(.right), name: nil, hints: ["→↓ A"]))
    }

    @Test func hintsAreCappedAtMaximum() {
        let recorder = HintRecorder()
        recorder.lines = ["a", "b", "c", "d", "e"]
        let (controller, surface) = makeController(recorder)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        #expect(surface.calls.last == .setHUDGesture(Gesture(.right), name: nil, hints: ["a", "b", "c"]))
    }

    @Test func hintsReceiveMergedGesture() {
        let recorder = HintRecorder()
        let (controller, _) = makeController(recorder)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(update(point: point(20, 20), direction: .down))
        #expect(recorder.queried == [Gesture(.right), Gesture(.right, .down)])
    }

    @Test func hintsNotQueriedWithoutAddedDirection() {
        let recorder = HintRecorder()
        let (controller, _) = makeController(recorder)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(update(point: point(21)))
        #expect(recorder.queried.count == 1)
    }

    @Test func overflowShowsNoHints() {
        let recorder = HintRecorder()
        recorder.lines = ["x"]
        let (controller, surface) = makeController(recorder)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(update(point: point(20, 20), overflowed: true))
        #expect(surface.calls.contains(.setHUDText(GestureFeedbackController.overflowText, hints: [])))
        #expect(recorder.queried.count == 1)
    }

    @Test func recognizedEndDropsHints() {
        let recorder = HintRecorder()
        recorder.lines = ["x"]
        let (controller, surface) = makeController(recorder)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.present(.end(.recognized(Gesture(.right))))
        #expect(surface.calls == [.hideTrail, .setHUDGesture(Gesture(.right), name: nil, hints: [])])
        #expect(recorder.queried.count == 1)
    }

    // MARK: Persistent text (issue #77)

    private func makePersistentController() -> (GestureFeedbackController, RecordingFeedbackSurface, ManualOneShotTimer) {
        let surface = RecordingFeedbackSurface()
        let timer = ManualOneShotTimer()
        return (GestureFeedbackController(surface: surface, timer: timer), surface, timer)
    }


    @Test func persistentTextShowsWithoutTimer() {
        let (controller, surface, timer) = makePersistentController()
        controller.showPersistentText("Zum Beenden bestätigen: ↑↓↑→")
        #expect(timer.pendingDelay == nil)
        #expect(surface.calls == [.setHUDText("Zum Beenden bestätigen: ↑↓↑→")])
    }

    @Test func persistentTextEndsLingerOfQuitStroke() {
        let (controller, surface, timer) = makePersistentController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.recognized(Gesture(.right))))
        #expect(timer.pendingDelay != nil)
        controller.showPersistentText("prompt")
        #expect(timer.pendingDelay == nil)
        timer.fire()
        #expect(!surface.calls.contains(.hideHUD))
        #expect(surface.calls.last == .setHUDText("prompt"))
    }

    @Test func hidePersistentHidesWhenIdle() {
        let (controller, surface, _) = makePersistentController()
        controller.showPersistentText("prompt")
        controller.hidePersistentText()
        #expect(surface.calls == [.setHUDText("prompt"), .hideHUD])
    }

    @Test func hidePersistentKeepsLingerOfFinishedStroke() {
        let (controller, surface, timer) = makePersistentController()
        controller.showPersistentText("prompt")
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.recognized(Gesture(.right))))
        controller.hidePersistentText()
        #expect(!surface.calls.contains(.hideHUD))
        timer.fire()
        #expect(surface.calls.last == .hideHUD)
    }

    @Test func strokeDrawsOverPersistentText() {
        let (controller, surface, _) = makePersistentController()
        controller.showPersistentText("prompt")
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        #expect(surface.calls.contains(.setHUDGesture(Gesture(.right), name: nil)))
    }

    @Test func hideWithoutShowIsNoOp() {
        let (controller, surface, _) = makePersistentController()
        controller.hidePersistentText()
        #expect(surface.calls.isEmpty)
    }

    @Test func discardedStrokeDuringPersistentHidesOnce() {
        let (controller, surface, _) = makePersistentController()
        controller.showPersistentText("prompt")
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.present(.end(.discarded))
        controller.hidePersistentText()
        #expect(surface.calls.filter { $0 == .hideHUD }.count == 1)
    }

    @Test func showPersistentTextWhileStrokeVisibleDefersUntilHide() {
        let (controller, surface, _) = makePersistentController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        controller.showPersistentText("prompt")
        #expect(surface.calls.contains(.setHUDText("prompt")))
        controller.hidePersistentText()
        #expect(!surface.calls.contains(.hideHUD))
    }

    @Test func endLingerIsNoOpWhilePersistentTextShown() {
        let (controller, surface, _) = makePersistentController()
        controller.showPersistentText("prompt")
        controller.endLinger()
        #expect(!surface.calls.contains(.hideHUD))
        #expect(surface.calls.last == .setHUDText("prompt"))
    }

    // MARK: - Transient text (issue #80)

    @Test func transientTextShowsAndHidesAfterDuration() {
        let (controller, surface, timer) = makePersistentController()
        controller.showTransientText("App nicht verfügbar: Safari")
        #expect(surface.calls == [.setHUDText("App nicht verfügbar: Safari")])
        #expect(timer.pendingDelay == GestureFeedbackController.transientTextDuration)

        timer.fire()
        #expect(surface.calls == [.setHUDText("App nicht verfügbar: Safari"), .hideHUD])
        #expect(timer.pendingDelay == nil)
    }

    @Test func transientTextSkippedDuringStroke() {
        let (controller, surface, timer) = makePersistentController()
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        surface.calls.removeAll()
        controller.showTransientText("App nicht verfügbar: Safari")
        #expect(surface.calls.isEmpty)
        #expect(timer.pendingDelay == nil)
    }

    @Test func transientTextReplacesPersistentText() {
        let (controller, surface, timer) = makePersistentController()
        controller.showPersistentText("prompt")
        controller.showTransientText("App nicht verfügbar: Safari")
        #expect(!controller.isPersistentTextShown)
        #expect(surface.calls.last == .setHUDText("App nicht verfügbar: Safari"))
        timer.fire()
        #expect(surface.calls.last == .hideHUD)
    }

    @Test func strokeAfterTransientCancelsItsTimer() {
        let (controller, _, timer) = makePersistentController()
        controller.showTransientText("App nicht verfügbar: Safari")
        #expect(timer.pendingDelay != nil)
        controller.present(update(isFirst: true, point: point(20), direction: .right))
        #expect(timer.pendingDelay == nil)
    }
}
