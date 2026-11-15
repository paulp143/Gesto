import Testing
@testable import GestoCore

@Suite("ActionMap")
struct ActionMapTests {
    @Test(arguments: [
        (Gesture(.left), GestureAction.back),
        (Gesture(.right), .forward),
        (Gesture(.up, .left), .undo),
        (Gesture(.up, .right), .redo),
        (Gesture(.down, .right), .closeWindow),
        (Gesture(.up, .down), .openSettings),
        (Gesture(.down), .openAppMenu),
    ] as [(Gesture, GestureAction)])
    func resolvesCoreActions(gesture: Gesture, expected: GestureAction) {
        #expect(ActionMap.globalDefaults.action(for: gesture) == expected)
    }

    @Test func defaultsCoverAllActions() {
        #expect(Set(ActionMap.globalDefaults.bindings.values) == Set(GestureAction.allCases))
    }

    @Test func unknownGestureGivesNil() {
        #expect(ActionMap.globalDefaults.action(for: Gesture(.up)) == nil)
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
        #expect(GestureAction.allCases.map(\.rawValue) == [
            "back", "forward", "undo", "redo", "closeWindow", "openSettings", "openAppMenu", "quitApp",
            "newWindow", "save", "saveAs", "newFolder", "rename", "openFinder",
            "selectAll", "copy", "paste", "cut", "italic",
            "toggleSidebar", "openHelp", "spotlight", "find", "switchApp",
            "screenshot", "openGestoSettings",
        ])
    }

    @Test func quitAppDefaultsToUpDownUpLeft() {
        #expect(ActionMap.globalDefaults.action(for: Gesture(.up, .down, .up, .left)) == .quitApp)
    }

    /// ←, → and ↓ are the only single-direction bindings; ↑ stays free.
    @Test func singleDirectionGesturesBindBackForwardAndMenu() {
        #expect(ActionMap.globalDefaults.action(for: Gesture(.left)) == .back)
        #expect(ActionMap.globalDefaults.action(for: Gesture(.right)) == .forward)
        #expect(ActionMap.globalDefaults.action(for: Gesture(.up)) == nil)
        #expect(ActionMap.globalDefaults.action(for: Gesture(.down)) == .openAppMenu)
    }
}
