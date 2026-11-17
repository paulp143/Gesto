import GestoCore
import Testing

@MainActor
private final class Results {
    var captures: [GestureCapture] = []
    var ends: [TutorialEnd] = []
}

@MainActor
private func makeModel(
    _ exercises: [TutorialExercise] = [.anyGesture, .direction(.right)]
) -> (model: TutorialModel, capture: GestureCaptureController, source: FakeGestureCaptureSource) {
    let source = FakeGestureCaptureSource()
    let capture = GestureCaptureController()
    capture.attach(source)
    let model = TutorialModel(progress: TutorialProgress(basicExercises: exercises), capture: capture)
    return (model, capture, source)
}

/// Lets deferred main-actor completions run.
@MainActor
private func settle() async {
    for _ in 0..<5 {
        await Task.yield()
    }
}

@MainActor
private func isHint(_ feedback: TutorialModel.Feedback) -> Bool {
    if case .hint = feedback { return true }
    return false
}

@MainActor
@Suite("Tutorial model")
struct TutorialModelTests {
    @Test("Not armed until the window is key")
    func notArmedUntilKey() {
        let (model, capture, source) = makeModel()
        #expect(source.beginCount == 0)
        #expect(model.availability == .windowInactive)
        model.windowKeyDidChange(true)
        #expect(capture.owner == .tutorial)
        #expect(model.availability == .ready)
    }

    @Test("Accepted gesture confirms and re-arms")
    func acceptedGestureConfirmsAndRearms() async {
        let (model, _, source) = makeModel()
        model.windowKeyDidChange(true)
        source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(model.feedback == .confirmed("Erkannt: ↑"))
        #expect(model.progress.solvedExerciseCount == 1)
        #expect(source.beginCount == 2)
    }

    @Test("Wrong gesture hints and stays on the exercise")
    func wrongGestureHintsAndStays() async {
        let (model, capture, source) = makeModel()
        model.windowKeyDidChange(true)
        source.deliver(.gesture(Gesture(.up)))
        await settle()
        let countBefore = source.beginCount
        source.deliver(.gesture(Gesture(.down)))
        await settle()
        #expect(isHint(model.feedback))
        #expect(model.progress.solvedExerciseCount == 1)
        #expect(source.beginCount == countBefore + 1)
        #expect(capture.owner == .tutorial)
    }

    @Test("Click and overflow hint and stay", arguments: [GestureCapture.click, .overflow])
    func clickAndOverflowHintAndStay(_ capture: GestureCapture) async {
        let (model, controller, source) = makeModel()
        model.windowKeyDidChange(true)
        source.deliver(capture)
        await settle()
        #expect(isHint(model.feedback))
        #expect(model.progress.solvedExerciseCount == 0)
        #expect(controller.owner == .tutorial)
    }

    @Test("Interruption shows no hint and re-arms")
    func interruptionShowsNoHintAndRearms() async {
        let (model, capture, source) = makeModel()
        model.windowKeyDidChange(true)
        source.deliver(.interrupted)
        await settle()
        #expect(model.feedback == .none)
        #expect(capture.owner == .tutorial)
    }

    @Test("Interruption while input is unavailable, then recovery")
    func interruptionWhileUnavailableThenRecovery() async {
        let (model, capture, source) = makeModel()
        model.windowKeyDidChange(true)
        source.canCapture = false
        source.deliver(.interrupted)
        await settle()
        #expect(model.availability == .inputUnavailable)
        source.canCapture = true
        model.inputDidChange()
        #expect(capture.owner == .tutorial)
        #expect(model.availability == .ready)
    }

    @Test("A later settings capture is not taken back")
    func laterSettingsCaptureIsNotTakenBack() async {
        // The controller holds its source weakly, so the source must stay alive via this binding.
        let (model, capture, source) = makeModel()
        _ = source
        model.windowKeyDidChange(true)
        _ = capture.beginCapture(owner: .settings) { _ in }
        await settle()
        #expect(capture.owner == .settings)
        model.inputDidChange()
        #expect(capture.owner == .settings)
    }

    @Test("Becoming key preempts a settings capture")
    func becomingKeyPreemptsSettingsCapture() async {
        // The controller holds its source weakly, so the source must stay alive via this binding.
        let (model, capture, source) = makeModel()
        _ = source
        let results = Results()
        _ = capture.beginCapture(owner: .settings) { results.captures.append($0) }
        model.windowKeyDidChange(true)
        await settle()
        #expect(capture.owner == .tutorial)
        #expect(results.captures == [.interrupted])
    }

    @Test("Resigning key cancels only the own capture")
    func resigningKeyCancelsOnlyOwnCapture() {
        let (model, capture, source) = makeModel()
        model.windowKeyDidChange(true)
        model.windowKeyDidChange(false)
        #expect(source.cancelCount == 1)
        #expect(model.availability == .windowInactive)
        #expect(capture.owner == nil)
    }

    @Test("Resigning key leaves a settings capture alone")
    func resigningKeyLeavesSettingsCaptureAlone() {
        let (model, capture, source) = makeModel()
        model.windowKeyDidChange(true)
        _ = capture.beginCapture(owner: .settings) { _ in }
        let cancelsBefore = source.cancelCount
        model.windowKeyDidChange(false)
        #expect(source.cancelCount == cancelsBefore)
        #expect(capture.owner == .settings)
    }

    @Test("A late completion after resigning key is ignored")
    func lateCompletionAfterResignIsIgnored() async {
        let (model, _, source) = makeModel()
        model.windowKeyDidChange(true)
        source.deliver(.gesture(Gesture(.up)))
        model.windowKeyDidChange(false)
        await settle()
        #expect(model.progress.solvedExerciseCount == 0)
        #expect(model.feedback == .none)
    }

    @Test("Continue is blocked until the step is done")
    func continueBlockedUntilDone() {
        let (model, _, _) = makeModel()
        model.continueToNextStep()
        #expect(model.progress.stepIndex == 0)
    }

    @Test("A text step disarms the capture")
    func textStepDisarms() async {
        let (model, capture, source) = makeModel()
        model.windowKeyDidChange(true)
        source.deliver(.gesture(Gesture(.up)))
        await settle()
        source.deliver(.gesture(Gesture(.right)))
        await settle()
        #expect(capture.owner == nil)
        model.continueToNextStep()
        #expect(model.progress.currentStep == .appMenu)
        #expect(capture.owner == nil)
    }

    @Test("The last continue finishes once as completed")
    func lastContinueFinishesCompleted() async {
        let (model, _, source) = makeModel()
        let results = Results()
        model.onFinish = { results.ends.append($0) }
        model.windowKeyDidChange(true)
        source.deliver(.gesture(Gesture(.up)))
        await settle()
        source.deliver(.gesture(Gesture(.right)))
        await settle()
        model.continueToNextStep()
        model.continueToNextStep()
        model.continueToNextStep()
        #expect(results.ends == [.completed])
    }

    @Test("Skip finishes once as skipped")
    func skipFinishesSkippedOnce() {
        let (model, _, _) = makeModel()
        let results = Results()
        model.onFinish = { results.ends.append($0) }
        model.skip()
        model.skip()
        #expect(results.ends == [.skipped])
    }

    @Test("Closing skips unless the tutorial already finished")
    func windowCloseSkipsUnlessFinished() async {
        let (unfinished, _, _) = makeModel()
        let unfinishedResults = Results()
        unfinished.onFinish = { unfinishedResults.ends.append($0) }
        unfinished.windowDidClose()
        #expect(unfinishedResults.ends == [.skipped])

        let (finished, _, source) = makeModel()
        let finishedResults = Results()
        finished.onFinish = { finishedResults.ends.append($0) }
        finished.windowKeyDidChange(true)
        source.deliver(.gesture(Gesture(.up)))
        await settle()
        source.deliver(.gesture(Gesture(.right)))
        await settle()
        finished.continueToNextStep()
        finished.continueToNextStep()
        finished.continueToNextStep()
        finished.windowDidClose()
        #expect(finishedResults.ends == [.completed])
    }
}
