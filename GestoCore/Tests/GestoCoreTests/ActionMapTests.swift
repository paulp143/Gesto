import Testing
@testable import GestoCore

@Suite("ActionMap")
struct ActionMapTests {
    @Test(arguments: [
        (Gesture(.left), GestureAction.back),
        (Gesture(.up, .left), .undo),
        (Gesture(.up, .right), .redo),
        (Gesture(.down, .right), .closeWindow),
        (Gesture(.up, .down), .openSettings),
    ] as [(Gesture, GestureAction)])
    func resolvesCoreActions(gesture: Gesture, expected: GestureAction) {
        #expect(ActionMap.globalDefaults.action(for: gesture) == expected)
    }

    @Test func defaultsCoverAllActions() {
        #expect(Set(ActionMap.globalDefaults.bindings.values) == Set(GestureAction.allCases))
    }

    @Test func unknownGestureGivesNil() {
        #expect(ActionMap.globalDefaults.action(for: Gesture(.down)) == nil)
        #expect(ActionMap.globalDefaults.action(for: Gesture(.right, .left, .right)) == nil)
    }

    @Test func emptyGestureGivesNil() {
        #expect(ActionMap.globalDefaults.action(for: .empty) == nil)
    }

    @Test func emptyBindingIsDropped() {
        #expect(ActionMap([.empty: .undo, Gesture(.up): .redo]).bindings.count == 1)
    }

    @Test func customMap() {
        let map = ActionMap([Gesture(.down): .undo])
        #expect(map.action(for: Gesture(.down)) == .undo)
        #expect(map.action(for: Gesture(.left)) == nil)
    }

    @Test func duplicateDirectionsResolve() {
        #expect(ActionMap.globalDefaults.action(for: Gesture([.left, .left])) == .back)
    }

    @Test func actionRawValuesAreStable() {
        #expect(GestureAction.allCases.map(\.rawValue) == ["back", "undo", "redo", "closeWindow", "openSettings"])
    }
}
