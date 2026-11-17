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
            "newWindow", "save", "saveAs", "newFolder", "rename",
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

    @Test func appDefaultFinderOnLeftRightUp() {
        let gesture = Gesture(.left, .right, .up)
        #expect(ActionMap.globalDefaults.appBindings[gesture] == .finder)
        #expect(ActionMap.globalDefaults.reference(for: gesture) == .activateApp(.finder))
    }

    @Test func appBindingsLoseToBuiltInAndSystem() {
        let g1 = Gesture(.down)
        let g2 = Gesture(.up)
        let g3 = Gesture(.left)
        let map = ActionMap(
            [g1: .undo],
            systemBindings: [g2: .volumeUp],
            appBindings: [g1: .finder, g2: .finder, g3: .finder]
        )
        #expect(map.reference(for: g1) == .builtIn(.undo))
        #expect(map.reference(for: g2) == .system(.volumeUp))
        #expect(map.reference(for: g3) == .activateApp(.finder))
        #expect(map.appBindings == [g3: .finder])
    }

    @Test func emptyAppBindingDropped() {
        let map = ActionMap(appBindings: [.empty: .finder])
        #expect(map.appBindings.isEmpty)
        #expect(map.allReferences.isEmpty)
    }
}
