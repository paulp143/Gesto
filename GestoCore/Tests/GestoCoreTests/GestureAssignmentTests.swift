import Testing
@testable import GestoCore

@Suite("Gesture assignment")
struct GestureAssignmentTests {
    let defaults = ActionMap.globalDefaults

    @Test("Free gesture is accepted")
    func freeGestureAccepted() {
        let bindings = ActionBindings(defaults)
        let gFree = Gesture(.down, .up)
        let result = GestureAssignment.evaluate(.gesture(gFree), for: .builtIn(.redo), globalBindings: bindings)
        #expect(result == .accepted(gFree))
    }

    @Test("Gesture bound to different action is a conflict")
    func gestureBoundToDifferentActionIsConflict() {
        let bindings = ActionBindings(defaults)
        let result = GestureAssignment.evaluate(.gesture(Gesture(.left)), for: .builtIn(.redo), globalBindings: bindings)
        #expect(result == .conflict(gesture: Gesture(.left), with: .builtIn(.back)))
    }

    @Test("Gesture already bound to same action is accepted")
    func gestureAlreadyBoundToSameActionAccepted() {
        let bindings = ActionBindings(defaults)
        let result = GestureAssignment.evaluate(.gesture(Gesture(.left)), for: .builtIn(.back), globalBindings: bindings)
        #expect(result == .accepted(Gesture(.left)))
    }

    @Test("Replacing current gesture allows re-recording it even if bound to another action")
    func replacingCurrentGestureAccepted() {
        let bindings = ActionBindings(defaults)
        let result = GestureAssignment.evaluate(.gesture(Gesture(.left)), for: .builtIn(.redo), replacing: Gesture(.left), globalBindings: bindings)
        #expect(result == .accepted(Gesture(.left)))
    }

    @Test("Default gesture freed by .removed is accepted")
    func freedDefaultGestureAccepted() {
        var settings = GestoSettings()
        settings.setGlobalBinding(nil, for: Gesture(.left), defaults: defaults)
        let bindings = settings.globalBindings(defaults: defaults)

        let result = GestureAssignment.evaluate(.gesture(Gesture(.left)), for: .builtIn(.redo), globalBindings: bindings)
        #expect(result == .accepted(Gesture(.left)))
    }

    @Test("Non-gesture captures return corresponding assignment cases")
    func nonGestureCaptures() {
        let bindings = ActionBindings(defaults)
        #expect(GestureAssignment.evaluate(.click, for: .builtIn(.undo), globalBindings: bindings) == .noGesture)
        #expect(GestureAssignment.evaluate(.overflow, for: .builtIn(.undo), globalBindings: bindings) == .tooManyDirections)
        #expect(GestureAssignment.evaluate(.interrupted, for: .builtIn(.undo), globalBindings: bindings) == .interrupted)
        #expect(GestureAssignment.evaluate(.gesture(.empty), for: .builtIn(.undo), globalBindings: bindings) == .noGesture)
    }

    @Test("Convenience evaluate for SystemFunction forwards correctly")
    func convenienceSystemFunctionEvaluate() {
        let bindings = ActionBindings(defaults)
        let result = GestureAssignment.evaluate(.gesture(Gesture(.down, .up)), for: .volumeUp, globalBindings: bindings)
        #expect(result == .accepted(Gesture(.down, .up)))
    }
}

@Suite("Gesture assignment for free gestures")
struct GestureAssignmentFreeTests {
    let bindings = ActionBindings(ActionMap.globalDefaults)

    @Test("a click gives noGesture")
    func clickGivesNoGesture() {
        #expect(GestureAssignment.evaluate(.click, freeIn: bindings) == .noGesture)
    }

    @Test("too many directions give tooManyDirections")
    func overflowGivesTooMany() {
        #expect(GestureAssignment.evaluate(.overflow, freeIn: bindings) == .tooManyDirections)
    }

    @Test("interrupted input gives interrupted")
    func interruptedGivesInterrupted() {
        #expect(GestureAssignment.evaluate(.interrupted, freeIn: bindings) == .interrupted)
    }

    @Test("an empty gesture gives noGesture")
    func emptyGestureGivesNoGesture() {
        #expect(GestureAssignment.evaluate(.gesture(Gesture([])), freeIn: bindings) == .noGesture)
    }

    @Test("a free gesture is accepted")
    func freeAccepted() {
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.down, .up)), freeIn: bindings) == .accepted(Gesture(.down, .up)))
    }

    @Test("an occupied gesture is a conflict with its current binding")
    func occupiedConflicts() {
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.left)), freeIn: bindings)
            == .conflict(gesture: Gesture(.left), with: .builtIn(.back)))
    }
}
