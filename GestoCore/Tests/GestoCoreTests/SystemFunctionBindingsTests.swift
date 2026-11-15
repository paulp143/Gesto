import Testing
@testable import GestoCore

@Suite("System function bindings")
struct SystemFunctionBindingsTests {
    private let defaults = ActionMap.globalDefaults

    private func global(_ system: [SystemFunction: Gesture] = [:]) -> ActionBindings {
        ActionBindings.global(defaults: defaults, systemFunctions: system)
    }

    // MARK: - global

    @Test func withoutSystemGesturesTheResultIsTheDefaults() {
        #expect(global() == ActionBindings(defaults))
    }

    @Test func systemGesturesAreAddedAsSystemActions() {
        let bindings = global([.volumeUp: Gesture(.up), .missionControl: Gesture(.up, .down, .up)])
        #expect(bindings.action(for: Gesture(.up)) == .system(.volumeUp))
        #expect(bindings.action(for: Gesture(.up, .down, .up)) == .system(.missionControl))
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(bindings.actions.count == ActionBindings(defaults).actions.count + 2)
    }

    @Test func aDefaultGestureIsNeverReplaced() {
        let bindings = global([.volumeUp: Gesture(.left)])
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
    }

    @Test func theFirstFunctionWinsWhenTwoShareAGesture() {
        let customDefaults = ActionMap([Gesture(.left): .back])
        let bindings = ActionBindings.global(defaults: customDefaults, systemFunctions: [.volumeDown: Gesture(.up), .volumeUp: Gesture(.up)])
        // `volumeUp` comes before `volumeDown` in `SystemFunction.allCases`.
        #expect(bindings.action(for: Gesture(.up)) == .system(.volumeUp))
        #expect(bindings.actions.values.contains(.system(.volumeDown)) == false)
    }

    @Test func emptyGesturesAreDropped() {
        let bindings = global([.toggleMute: .empty])
        #expect(bindings == ActionBindings(defaults))
    }

    // MARK: - evaluate

    @Test(arguments: [Gesture(.up), Gesture(.up, .down, .up), Gesture(.right, .down)])
    func aFreeGestureIsAccepted(gesture: Gesture) {
        #expect(GestureAssignment.evaluate(.gesture(gesture), for: .volumeUp, globalBindings: global())
            == .accepted(gesture))
    }

    @Test func recordingTheFunctionsOwnGestureAgainIsAccepted() {
        let bindings = global([.volumeUp: Gesture(.up)])
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.up)), for: .volumeUp, globalBindings: bindings)
            == .accepted(Gesture(.up)))
    }

    @Test func aDefaultGestureIsAConflict() {
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.left)), for: .volumeUp, globalBindings: global())
            == .conflict(gesture: Gesture(.left), with: .builtIn(.back)))
    }

    @Test func theAppMenuGestureIsAConflict() {
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.down)), for: .toggleMute, globalBindings: global())
            == .conflict(gesture: Gesture(.down), with: .builtIn(.openAppMenu)))
    }

    @Test func anotherFunctionsGestureIsAConflict() {
        let bindings = global([.volumeUp: Gesture(.up)])
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.up)), for: .volumeDown, globalBindings: bindings)
            == .conflict(gesture: Gesture(.up), with: .system(.volumeUp)))
    }

    @Test func aPrefixOfABoundGestureIsNoConflict() {
        // ← is bound (back); ←↑ is a different gesture, and ↑↓↑ is free.
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.up, .down, .up)), for: .volumeUp, globalBindings: global())
            == .accepted(Gesture(.up, .down, .up)))
        // And the other way round: ← is a conflict, but a longer bound gesture does not block its prefix.
        let longer = global([.volumeUp: Gesture(.up, .down, .up)])
        #expect(GestureAssignment.evaluate(.gesture(Gesture(.up)), for: .volumeDown, globalBindings: longer)
            == .accepted(Gesture(.up)))
    }

    @Test func aClickGivesNoGesture() {
        #expect(GestureAssignment.evaluate(.click, for: .volumeUp, globalBindings: global()) == .noGesture)
    }

    @Test func anEmptyGestureGivesNoGesture() {
        #expect(GestureAssignment.evaluate(.gesture(.empty), for: .volumeUp, globalBindings: global()) == .noGesture)
    }

    @Test func anOverflowGivesTooManyDirections() {
        #expect(GestureAssignment.evaluate(.overflow, for: .volumeUp, globalBindings: global()) == .tooManyDirections)
    }

    @Test func anInterruptionGivesInterrupted() {
        #expect(GestureAssignment.evaluate(.interrupted, for: .volumeUp, globalBindings: global()) == .interrupted)
    }
}
