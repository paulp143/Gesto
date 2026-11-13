import Foundation
import GestoCore
import Testing

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class BehaviorRecordingPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

/// The shipped VS Code profile on its way from the catalog through the switcher and the
/// dispatcher, as `AppDelegate` wires it (issues #12, #13).
@MainActor
@Suite("VS Code profile behavior")
struct VSCodeProfileBehaviorTests {
    private let vsCode = VSCodeProfileTests.bundleIdentifier

    private func makeSwitcher() -> (ProfileSwitcher, GestureActionDispatcher, BehaviorRecordingPerformer) {
        let performer = BehaviorRecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        let switcher = ProfileSwitcher(catalog: VSCodeProfileTests.loadCatalog(), dispatcher: dispatcher)
        return (switcher, dispatcher, performer)
    }

    @Test func activatingVSCodeRoutesGesturesToTheProfile() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let profile = try VSCodeProfileTests.expectedBindings()
        let goBack = try #require(profile.action(for: Gesture(.left)))
        let goForward = try #require(profile.action(for: Gesture(.right)))
        let reload = try #require(profile.action(for: Gesture(.down, .up)))

        #expect(switcher.activate(bundleIdentifier: vsCode))
        dispatcher.dispatch(Gesture(.left))
        dispatcher.dispatch(Gesture(.right))
        dispatcher.dispatch(Gesture(.down, .up))
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed == [goBack, goForward, reload, .builtIn(.undo)])
    }

    @Test func leavingVSCodeRestoresBackAndComingBackReappliesTheProfile() throws {
        let (switcher, dispatcher, performer) = makeSwitcher()
        let profile = try VSCodeProfileTests.expectedBindings()
        let goBack = try #require(profile.action(for: Gesture(.left)))

        switcher.activate(bundleIdentifier: vsCode)
        #expect(switcher.activate(bundleIdentifier: "com.apple.finder"))
        dispatcher.dispatch(Gesture(.left))
        dispatcher.dispatch(Gesture(.right))
        #expect(switcher.activate(bundleIdentifier: vsCode))
        dispatcher.dispatch(Gesture(.left))
        #expect(performer.performed == [.builtIn(.back), .builtIn(.forward), goBack])
    }

    @Test func actionSwitchesDoNotTurnOffProfileGestures() throws {
        let (switcher, dispatcher, _) = makeSwitcher()
        let profile = try VSCodeProfileTests.expectedBindings()
        dispatcher.resolver.disabledActions = Set(GestureAction.allCases)
        switcher.activate(bundleIdentifier: vsCode)

        for (gesture, action) in profile.actions {
            #expect(dispatcher.resolver.resolve(gesture) == .enabled(action), "\(gesture)")
        }
        // The overridden ← and → no longer depend on the "back" and "forward" switches; the other globals still do.
        #expect(dispatcher.resolver.resolve(Gesture(.up, .left)) == .disabled(.undo))
        #expect(dispatcher.resolver.resolve(Gesture(.down, .right)) == .disabled(.closeWindow))
    }

    @Test func forwardSwitchDoesNotTurnOffGoForward() throws {
        let (switcher, dispatcher, _) = makeSwitcher()
        let bindings = try VSCodeProfileTests.expectedBindings()
        let goForward = try #require(bindings.action(for: Gesture(.right)))
        dispatcher.resolver.disabledActions = [.forward]
        switcher.activate(bundleIdentifier: vsCode)
        #expect(dispatcher.resolver.resolve(Gesture(.right)) == .enabled(goForward))
        switcher.activate(bundleIdentifier: "com.apple.TextEdit")
        #expect(dispatcher.resolver.resolve(Gesture(.right)) == .disabled(.forward))
    }

    @Test func onlyTheExactBundleIdentifierMatches() {
        let catalog = VSCodeProfileTests.loadCatalog()
        #expect(catalog.profile(forBundleIdentifier: "COM.MICROSOFT.VSCODE")?.source == "com.microsoft.VSCode.json")
        for other in ["com.microsoft.VSCodeInsiders", "com.todesktop.230313mzl4w4u92", "com.vscodium", ""] {
            #expect(catalog.profile(forBundleIdentifier: other) == nil, "\(other)")
        }
        #expect(catalog.profile(forBundleIdentifier: nil) == nil)
    }

    @Test func hudTitlesAreTheProfileTitles() throws {
        let titles = try VSCodeProfileTests.expectedBindings().actions.values.map(ActionPresentation.title(for:))
        #expect(Set(titles) == ["Go Back", "Go Forward", "Reload Window", "Close Tab", "Run in Terminal", "Duplicate Workspace", "New File"])
    }
}
