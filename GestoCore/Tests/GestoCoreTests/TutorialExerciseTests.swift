import Testing
@testable import GestoCore

@Suite("Tutorial exercises")
struct TutorialExerciseTests {
    @Test("Steps are ordered")
    func stepsAreOrdered() {
        #expect(TutorialStep.allCases == [.basicGestures, .appMenu, .settings])
    }

    @Test("Any gesture accepts every non-empty gesture")
    func anyGestureAcceptsEveryNonEmptyGesture() {
        #expect(TutorialExercise.anyGesture.accepts(Gesture(.up, .left)))
        #expect(TutorialExercise.anyGesture.accepts(Gesture(.down)))
        #expect(!TutorialExercise.anyGesture.accepts(.empty))
    }

    @Test("Direction accepts only its single direction", arguments: Direction.allCases)
    func directionAcceptsOnlyItsSingleDirection(_ direction: Direction) throws {
        let exercise = TutorialExercise.direction(direction)
        #expect(exercise.accepts(Gesture(direction)))
        for other in Direction.allCases where other != direction {
            #expect(!exercise.accepts(Gesture(other)))
            #expect(!exercise.accepts(Gesture(direction, other)))
        }
        #expect(!exercise.accepts(.empty))
    }

    @Test("Action accepts exactly its gesture")
    func actionAcceptsExactlyItsGesture() {
        let exercise = TutorialExercise.action(.undo, Gesture(.up, .left))
        #expect(exercise.accepts(Gesture(.up, .left)))
        #expect(!exercise.accepts(Gesture(.up)))
        #expect(!exercise.accepts(Gesture(.left, .up)))
        #expect(!exercise.accepts(.empty))
    }

    @Test("Expected gesture")
    func expectedGesture() {
        #expect(TutorialExercise.anyGesture.expectedGesture == nil)
        #expect(TutorialExercise.direction(.down).expectedGesture == Gesture(.down))
        #expect(TutorialExercise.action(.back, Gesture(.left)).expectedGesture == Gesture(.left))
    }

    @Test("Basic gestures keep their order")
    func basicGesturesOrder() {
        let exercises = TutorialExercise.basicGestures(back: Gesture(.left), undo: Gesture(.up, .left))
        #expect(exercises == [
            .direction(.right),
            .direction(.left),
            .direction(.up),
            .direction(.down),
            .action(.back, Gesture(.left)),
            .action(.undo, Gesture(.up, .left)),
        ])
    }

    @Test("Basic gestures omit nil actions")
    func basicGesturesOmitNilActions() {
        let onlyUndo = TutorialExercise.basicGestures(back: nil, undo: Gesture(.up, .left))
        #expect(onlyUndo.count == 5)
        #expect(onlyUndo.last == .action(.undo, Gesture(.up, .left)))

        let none = TutorialExercise.basicGestures(back: nil, undo: nil)
        #expect(none.count == 4)
    }

    @Test("Basic gestures start with the right arrow and never contain any gesture")
    func basicGesturesStartWithRight() {
        let exercises = TutorialExercise.basicGestures(back: Gesture(.left), undo: Gesture(.up, .left))
        #expect(exercises.first == .direction(.right))
        #expect(!exercises.contains(.anyGesture))
    }

    @Test("Default settings resolve back and undo")
    func settingsDefaultsResolveBackAndUndo() {
        let exercises = GestoSettings().tutorialBasicExercises(defaults: .globalDefaults)
        #expect(exercises.count == 6)
        #expect(exercises[4] == .action(.back, Gesture(.left)))
        #expect(exercises[5] == .action(.undo, Gesture(.up, .left)))
    }

    @Test("Rebound undo uses the user's gesture")
    func reboundUndoUsesUserGesture() {
        var settings = GestoSettings()
        settings.setGlobalBinding(nil, for: Gesture(.up, .left), defaults: .globalDefaults)
        settings.setGlobalBinding(.builtIn(.undo), for: Gesture(.down, .up, .left), defaults: .globalDefaults)
        let exercises = settings.tutorialBasicExercises(defaults: .globalDefaults)
        #expect(exercises.last == .action(.undo, Gesture(.down, .up, .left)))
    }

    @Test("Removed back gesture omits the exercise")
    func removedBackGestureOmitsExercise() {
        var settings = GestoSettings()
        settings.setGlobalBinding(nil, for: Gesture(.left), defaults: .globalDefaults)
        let exercises = settings.tutorialBasicExercises(defaults: .globalDefaults)
        #expect(exercises.count == 5)
        #expect(!exercises.contains { exercise in
            if case .action(.back, _) = exercise { return true }
            return false
        })
    }

    @Test("Disabled undo omits the exercise")
    func disabledUndoOmitsExercise() {
        var settings = GestoSettings()
        settings.setAction(.undo, enabled: false)
        let exercises = settings.tutorialBasicExercises(defaults: .globalDefaults)
        #expect(exercises.count == 5)
        #expect(!exercises.contains { exercise in
            if case .action(.undo, _) = exercise { return true }
            return false
        })
    }
}
