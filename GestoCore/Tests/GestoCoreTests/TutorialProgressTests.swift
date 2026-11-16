import Testing
@testable import GestoCore

private let fixtureExercises: [TutorialExercise] = [
    .anyGesture,
    .direction(.right),
    .action(.back, Gesture(.left)),
]

/// Progress with every basic exercise solved, ready to continue.
private func solved() -> TutorialProgress {
    var progress = TutorialProgress(basicExercises: fixtureExercises)
    _ = progress.record(.gesture(Gesture(.up)))
    _ = progress.record(.gesture(Gesture(.right)))
    _ = progress.record(.gesture(Gesture(.left)))
    return progress
}

@Suite("Tutorial progress")
struct TutorialProgressTests {
    @Test("Starts at step one of three")
    func startsAtStepOneOfThree() {
        let progress = TutorialProgress(basicExercises: fixtureExercises)
        #expect(progress.stepNumber == 1)
        #expect(progress.stepCount == 3)
        #expect(progress.currentStep == .basicGestures)
        #expect(progress.currentExercise == .anyGesture)
        #expect(!progress.canContinue)
        #expect(progress.end == nil)
    }

    @Test("Accepts exercises in order")
    func acceptsExercisesInOrder() {
        var progress = TutorialProgress(basicExercises: fixtureExercises)
        let first = progress.record(.gesture(Gesture(.up)))
        let second = progress.record(.gesture(Gesture(.right)))
        let third = progress.record(.gesture(Gesture(.left)))
        #expect(first == .accepted(.anyGesture, drawn: Gesture(.up)))
        #expect(second == .accepted(.direction(.right), drawn: Gesture(.right)))
        #expect(third == .accepted(.action(.back, Gesture(.left)), drawn: Gesture(.left)))
        #expect(progress.canContinue)
        #expect(progress.currentExercise == nil)
        #expect(progress.solvedExerciseCount == 3)
    }

    @Test("Wrong gesture stays on the exercise")
    func wrongGestureStays() {
        var progress = TutorialProgress(basicExercises: fixtureExercises)
        _ = progress.record(.gesture(Gesture(.up)))
        let attempt = progress.record(.gesture(Gesture(.left)))
        #expect(attempt == .wrongGesture(Gesture(.left)))
        #expect(progress.solvedExerciseCount == 1)
    }

    @Test("Click, overflow and interruption keep the state")
    func clickOverflowInterruptedKeepState() {
        var progress = TutorialProgress(basicExercises: fixtureExercises)
        let before = progress
        let click = progress.record(.click)
        #expect(click == .noGesture)
        #expect(progress == before)
        let overflow = progress.record(.overflow)
        #expect(overflow == .tooManyDirections)
        #expect(progress == before)
        let interrupted = progress.record(.interrupted)
        #expect(interrupted == .interrupted)
        #expect(progress == before)
    }

    @Test("Continue is blocked until the step is solved")
    func continueBlockedUntilSolved() {
        var progress = TutorialProgress(basicExercises: fixtureExercises)
        let moved = progress.continueToNextStep()
        #expect(moved == false)
        #expect(progress.stepIndex == 0)
    }

    @Test("Text steps continue at once")
    func textStepsContinueAtOnce() {
        var progress = solved()
        let moved = progress.continueToNextStep()
        #expect(moved)
        #expect(progress.currentStep == .appMenu)
        #expect(progress.stepNumber == 2)
        #expect(progress.canContinue)
        #expect(progress.currentExercise == nil)
        let attempt = progress.record(.gesture(Gesture(.right)))
        #expect(attempt == .ignored)
    }

    @Test("Last continue completes the tutorial")
    func lastContinueCompletes() {
        var progress = solved()
        _ = progress.continueToNextStep()
        _ = progress.continueToNextStep()
        let moved = progress.continueToNextStep()
        #expect(moved)
        #expect(progress.end == .completed)
        #expect(progress.isFinished)
        #expect(progress.currentStep == nil)
        #expect(progress.stepNumber == 3)
        #expect(progress.currentExercises.isEmpty)
    }

    @Test("Skip works from every step", arguments: 0...2)
    func skipFromEveryStep(_ steps: Int) {
        var progress = solved()
        for _ in 0..<steps {
            _ = progress.continueToNextStep()
        }
        let skipped = progress.skip()
        #expect(skipped)
        #expect(progress.end == .skipped)
    }

    @Test("Ended progress is terminal")
    func endedProgressIsTerminal() {
        var progress = solved()
        _ = progress.continueToNextStep()
        _ = progress.continueToNextStep()
        _ = progress.continueToNextStep()
        let skipped = progress.skip()
        #expect(skipped == false)
        #expect(progress.end == .completed)
        let moved = progress.continueToNextStep()
        #expect(moved == false)
        let attempt = progress.record(.gesture(Gesture(.up)))
        #expect(attempt == .ignored)
    }

    @Test("Empty exercise list can continue at once")
    func emptyExerciseListCanContinueAtOnce() {
        #expect(TutorialProgress(basicExercises: []).canContinue)
    }
}
