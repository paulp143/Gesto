import Foundation
import GestoCore
import Testing

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class FinderRecordingPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

/// The shipped Finder profile on its way from the catalog through the switcher and the
/// dispatcher, as `AppDelegate` wires it (issues #17–#20).
@MainActor
@Suite("Finder profile behavior")
struct FinderProfileBehaviorTests {
    private let finder = FinderProfileTests.bundleIdentifier

    private func makeSwitcher() -> (ProfileSwitcher, GestureActionDispatcher, FinderRecordingPerformer) {
        let performer = FinderRecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        let switcher = ProfileSwitcher(catalog: FinderProfileTests.loadCatalog(), dispatcher: dispatcher)
        return (switcher, dispatcher, performer)
    }

    private func expected(_ gesture: Gesture) throws -> BoundAction {
        let bindings = try FinderProfileTests.expectedBindings()
        return try #require(bindings.action(for: gesture))
    }

    @Test func activatingFinderRoutesGesturesToTheProfile() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let getInfo = try expected(Gesture(.down, .up))
        let copy = try expected(Gesture(.left, .down))
        let moveHere = try expected(Gesture(.right, .down))

        #expect(switcher.activate(bundleIdentifier: finder))
        #expect(switcher.activeProfile?.source == "com.apple.finder.json")
        dispatcher.dispatch(Gesture(.down, .up))
        dispatcher.dispatch(Gesture(.left, .down))
        dispatcher.dispatch(Gesture(.right, .down))
        dispatcher.dispatch(Gesture(.left))
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed == [getInfo, copy, moveHere, .builtIn(.back), .builtIn(.undo)])
    }

    @Test func leavingFinderRestoresTheGlobalGesturesAndComingBackReappliesTheProfile() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let getInfo = try expected(Gesture(.down, .up))

        switcher.activate(bundleIdentifier: finder)
        #expect(switcher.activate(bundleIdentifier: "com.apple.TextEdit"))
        #expect(switcher.activeProfile == nil)
        #expect(dispatcher.dispatch(Gesture(.down, .up)) == .enabled(.builtIn(.screenshot)))
        #expect(dispatcher.dispatch(Gesture(.left, .down)) == .unbound)
        #expect(dispatcher.dispatch(Gesture(.right, .down)) == .unbound)
        dispatcher.dispatch(Gesture(.left))
        #expect(switcher.activate(bundleIdentifier: finder))
        dispatcher.dispatch(Gesture(.down, .up))
        #expect(performer.performed == [.builtIn(.screenshot), .builtIn(.back), getInfo])
    }

    @Test func switchingBetweenVSCodeAndFinderAppliesEachProfile() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let vsCode = try VSCodeProfileTests.expectedBindings()
        let reload = try #require(vsCode.action(for: Gesture(.down, .up)))
        let newFile = try #require(vsCode.action(for: Gesture(.left, .down)))
        let getInfo = try expected(Gesture(.down, .up))
        let copy = try expected(Gesture(.left, .down))

        switcher.activate(bundleIdentifier: VSCodeProfileTests.bundleIdentifier)
        dispatcher.dispatch(Gesture(.down, .up))
        dispatcher.dispatch(Gesture(.left, .down))
        switcher.activate(bundleIdentifier: finder)
        dispatcher.dispatch(Gesture(.down, .up))
        dispatcher.dispatch(Gesture(.left, .down))
        dispatcher.dispatch(Gesture(.left))
        #expect(performer.performed == [reload, newFile, getInfo, copy, .builtIn(.back)])
    }

    /// Issue #18: the previous folder is the global Back, with its built-in title.
    @Test func backInFinderIsTheGlobalBack() {
        let (switcher, dispatcher, _) = makeSwitcher()
        switcher.activate(bundleIdentifier: finder)
        #expect(dispatcher.resolver.resolve(Gesture(.left)) == .enabled(.builtIn(.back)))
        #expect(ActionPresentation.title(for: .builtIn(.back)) == "Zurück")
    }

    @Test func backSwitchTurnsOffBackInFinder() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let getInfo = try expected(Gesture(.down, .up))
        dispatcher.resolver.disabledActions = [.back]
        switcher.activate(bundleIdentifier: finder)

        #expect(dispatcher.dispatch(Gesture(.left)) == .disabled(.back))
        #expect(performer.performed.isEmpty)
        dispatcher.dispatch(Gesture(.down, .up))
        #expect(performer.performed == [getInfo])
        dispatcher.resolver.disabledActions = []
        dispatcher.dispatch(Gesture(.left))
        #expect(performer.performed == [getInfo, .builtIn(.back)])
    }

    /// The next folder is the global Forward, with its built-in title.
    @Test func forwardInFinderIsTheGlobalForward() {
        let (switcher, dispatcher, _) = makeSwitcher()
        switcher.activate(bundleIdentifier: finder)
        #expect(dispatcher.resolver.resolve(Gesture(.right)) == .enabled(.builtIn(.forward)))
        #expect(ActionPresentation.title(for: .builtIn(.forward)) == "Vorwärts")
    }

    @Test func forwardSwitchTurnsOffForwardInFinder() {
        let (switcher, dispatcher, performer) = makeSwitcher()
        dispatcher.resolver.disabledActions = [.forward]
        switcher.activate(bundleIdentifier: finder)

        #expect(dispatcher.dispatch(Gesture(.right)) == .disabled(.forward))
        #expect(performer.performed.isEmpty)
        #expect(dispatcher.dispatch(Gesture(.left)) == .enabled(.builtIn(.back)))
        dispatcher.resolver.disabledActions = []
        dispatcher.dispatch(Gesture(.right))
        #expect(performer.performed == [.builtIn(.back), .builtIn(.forward)])
    }

    @Test func actionSwitchesDoNotTurnOffFinderGestures() throws {
        let (switcher, dispatcher, _) = makeSwitcher()
        dispatcher.resolver.disabledActions = Set(GestureAction.allCases)
        switcher.activate(bundleIdentifier: finder)

        for (gesture, action) in try FinderProfileTests.expectedBindings().actions {
            #expect(dispatcher.resolver.resolve(gesture) == .enabled(action), "\(gesture)")
        }
        #expect(dispatcher.resolver.resolve(Gesture(.left)) == .disabled(.back))
        #expect(dispatcher.resolver.resolve(Gesture(.right)) == .disabled(.forward))
        #expect(dispatcher.resolver.resolve(Gesture(.up, .left)) == .disabled(.undo))
        #expect(dispatcher.resolver.resolve(Gesture(.down, .right)) == .disabled(.searchMenu))
        #expect(dispatcher.resolver.resolve(Gesture(.left, .right)) == .disabled(.closeTab))
    }

    /// Issue #20: moving is two independent gestures. Copy never pastes on its own, and
    /// Move Item Here does not depend on a previous gesture, so Gesto keeps no state.
    @Test func moveIsTwoIndependentGesturesWithoutState() throws {
        let copy = try expected(Gesture(.left, .down))
        let moveHere = try expected(Gesture(.right, .down))

        let (switcher, dispatcher, performer) = makeSwitcher()
        switcher.activate(bundleIdentifier: finder)
        dispatcher.dispatch(Gesture(.left, .down))
        #expect(performer.performed == [copy])
        dispatcher.dispatch(Gesture(.right, .down))
        #expect(performer.performed == [copy, moveHere])

        let (freshSwitcher, freshDispatcher, freshPerformer) = makeSwitcher()
        freshSwitcher.activate(bundleIdentifier: finder)
        freshDispatcher.dispatch(Gesture(.right, .down))
        #expect(freshPerformer.performed == [moveHere])
    }

    /// Issue #19: Get Info is a plain ⌘I. The selection check was left out on purpose
    /// (without a selection Finder shows the info of the current folder, see MANUAL.md).
    @Test func getInfoIsAPlainShortcutWithoutSelectionCheck() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let getInfo = try expected(Gesture(.down, .up))
        switcher.activate(bundleIdentifier: finder)
        #expect(dispatcher.dispatch(Gesture(.down, .up)) == .enabled(getInfo))
        #expect(performer.performed == [getInfo])
    }

    @Test func onlyTheExactBundleIdentifierMatches() {
        let catalog = FinderProfileTests.loadCatalog()
        #expect(catalog.profile(forBundleIdentifier: "COM.APPLE.FINDER")?.source == "com.apple.finder.json")
        for other in ["com.apple.finder.Open", "com.cocoatech.PathFinder", "com.binarynights.ForkLift", "com.apple.TextEdit", ""] {
            #expect(catalog.profile(forBundleIdentifier: other) == nil, "\(other)")
        }
        #expect(catalog.profile(forBundleIdentifier: nil) == nil)
    }

    @Test func hudTitlesAreTheProfileTitles() throws {
        let titles = try FinderProfileTests.expectedBindings().actions.values.map(ActionPresentation.title(for:))
        #expect(Set(titles) == ["Get Info", "Copy", "Move Item Here"])
    }
}
