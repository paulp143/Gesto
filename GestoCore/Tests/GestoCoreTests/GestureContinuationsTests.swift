import Testing
@testable import GestoCore

private func custom(_ title: String, _ key: Character = "r") -> BoundAction {
    .custom(CustomAction(title: title, keys: KeyCombination(key: key, modifiers: [.control, .command])!))
}

@Suite("Gesture continuations")
struct GestureContinuationsTests {
    private static let testDefaults = ActionMap([
        Gesture(.left): .back,
        Gesture(.right): .forward,
        Gesture(.up, .left): .undo,
        Gesture(.up, .right): .redo,
        Gesture(.down, .right): .closeWindow,
        Gesture(.up, .down): .openSettings,
        Gesture(.down): .openAppMenu,
        Gesture(.up, .down, .up, .left): .quitApp,
    ])

    @Test func globalRightHasNoContinuations() {
        let result = ActionResolver(map: Self.testDefaults).continuations(of: Gesture(.right), limit: 3)
        #expect(result == [])
    }

    @Test func globalUpListsSettingsUndoRedoInOrder() {
        let result = ActionResolver(map: Self.testDefaults).continuations(of: Gesture(.up), limit: 3)
        #expect(result == [
            GestureBinding(gesture: Gesture(.up, .down), action: .builtIn(.openSettings)),
            GestureBinding(gesture: Gesture(.up, .left), action: .builtIn(.undo)),
            GestureBinding(gesture: Gesture(.up, .right), action: .builtIn(.redo)),
        ])
    }

    @Test func globalDownListsCloseWindowOnly() {
        let result = ActionResolver(map: Self.testDefaults).continuations(of: Gesture(.down), limit: 3)
        #expect(result == [
            GestureBinding(gesture: Gesture(.down, .right), action: .builtIn(.closeWindow)),
        ])
    }

    @Test func exactGestureIsExcluded() {
        let result = ActionResolver(map: Self.testDefaults).continuations(of: Gesture(.up, .left), limit: 3)
        #expect(result == [])
    }

    @Test func disabledBuiltInIsExcluded() {
        let resolver = ActionResolver(map: Self.testDefaults, disabledActions: [.undo])
        let gestures = resolver.continuations(of: Gesture(.up), limit: 3).map(\.gesture)
        #expect(gestures == [Gesture(.up, .down), Gesture(.up, .right), Gesture(.up, .down, .up, .left)])
    }

    @Test func customAndSystemAreIncludedShortestFirst() {
        let bindings = ActionBindings([
            Gesture(.right): custom("Go Forward", "]"),
            Gesture(.right, .down): custom("Run in Terminal", "t"),
            Gesture(.right, .up): custom("Duplicate Workspace", "d"),
            Gesture(.right, .down, .left): .system(.volumeUp),
        ])
        let result = ActionResolver(bindings: bindings).continuations(of: Gesture(.right), limit: 3)
        #expect(result == [
            GestureBinding(gesture: Gesture(.right, .up), action: custom("Duplicate Workspace", "d")),
            GestureBinding(gesture: Gesture(.right, .down), action: custom("Run in Terminal", "t")),
            GestureBinding(gesture: Gesture(.right, .down, .left), action: .system(.volumeUp)),
        ])
    }

    @Test func limitCapsResult() {
        let bindings = ActionBindings([
            Gesture(.up, .down): .builtIn(.undo),
            Gesture(.up, .left): .builtIn(.undo),
            Gesture(.up, .right): .builtIn(.undo),
            Gesture(.up, .down, .left): .builtIn(.undo),
            Gesture(.up, .left, .down): .builtIn(.undo),
        ])
        let resolver = ActionResolver(bindings: bindings)
        #expect(resolver.continuations(of: Gesture(.up), limit: 3).map(\.gesture)
            == [Gesture(.up, .down), Gesture(.up, .left), Gesture(.up, .right)])
        #expect(resolver.continuations(of: Gesture(.up), limit: 0) == [])
        #expect(resolver.continuations(of: Gesture(.up), limit: -1) == [])
    }

    @Test func orderIsIndependentOfInsertionOrder() {
        let entries: [(Gesture, BoundAction)] = [
            (Gesture(.up, .down), .builtIn(.undo)),
            (Gesture(.up, .left), .builtIn(.undo)),
            (Gesture(.up, .right), .builtIn(.undo)),
            (Gesture(.up, .down, .left), .builtIn(.undo)),
            (Gesture(.up, .left, .down), .builtIn(.undo)),
        ]
        let expected = ActionResolver(bindings: ActionBindings(Dictionary(uniqueKeysWithValues: entries)))
            .continuations(of: Gesture(.up), limit: 5)
        for _ in 0..<20 {
            let shuffled = Dictionary(uniqueKeysWithValues: entries.shuffled())
            let result = ActionResolver(bindings: ActionBindings(shuffled)).continuations(of: Gesture(.up), limit: 5)
            #expect(result == expected)
        }
    }

    @Test func emptyPrefixListsAllEnabledInOrder() {
        let gestures = ActionResolver(map: Self.testDefaults)
            .continuations(of: .empty, limit: .max)
            .map(\.gesture)
        #expect(gestures == [
            Gesture(.down),
            Gesture(.left),
            Gesture(.right),
            Gesture(.up, .down),
            Gesture(.up, .left),
            Gesture(.up, .right),
            Gesture(.down, .right),
            Gesture(.up, .down, .up, .left),
        ])
    }

    @Test func nonPrefixMatchIsExcluded() {
        let bindings = ActionBindings([Gesture(.down, .right): custom("X")])
        let result = ActionResolver(bindings: bindings).continuations(of: Gesture(.right), limit: 3)
        #expect(result == [])
    }

    @Test func profileOverlayIsUsed() {
        let profile = ActionProfile(
            bundleIdentifier: "com.example.app",
            source: "test.json",
            bindings: ActionBindings([Gesture(.right, .down): custom("Run")])
        )
        let catalog = ProfileCatalog(global: Self.testDefaults, profiles: [profile])

        let withProfile = ActionResolver(bindings: catalog.bindings(forBundleIdentifier: "com.example.app"))
            .continuations(of: Gesture(.right), limit: 3)
        #expect(withProfile == [GestureBinding(gesture: Gesture(.right, .down), action: custom("Run"))])

        let withoutProfile = ActionResolver(bindings: catalog.bindings(forBundleIdentifier: nil))
            .continuations(of: Gesture(.right), limit: 3)
        #expect(withoutProfile == [])
    }

    @Test func hintOrderRanksDirectionsUpDownLeftRight() {
        #expect(Gesture.precedesInHints(Gesture(.up), Gesture(.down)))
        #expect(Gesture.precedesInHints(Gesture(.down), Gesture(.left)))
        #expect(Gesture.precedesInHints(Gesture(.left), Gesture(.right)))
        #expect(!Gesture.precedesInHints(Gesture(.right), Gesture(.up)))
    }

    @Test func hintOrderPutsFewerDirectionsFirst() {
        #expect(Gesture.precedesInHints(Gesture(.right), Gesture(.up, .down)))
        #expect(!Gesture.precedesInHints(Gesture(.up, .down), Gesture(.right)))
    }
}
