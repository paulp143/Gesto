import Foundation
import Testing
@testable import GestoCore

@MainActor
private final class SwitcherRecordingPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@MainActor
@Suite("ProfileSwitcher")
struct ProfileSwitcherTests {
    private let editor = "com.example.editor"

    private func makeSwitcher(
        extraFiles: [ProfileFile] = []
    ) throws -> (ProfileSwitcher, GestureActionDispatcher, SwitcherRecordingPerformer) {
        let loaded = ProfileCatalog.load(
            [ProfileFile(name: "valid_full.json", data: try ProfileFixtureFiles.data("valid_full.json"))] + extraFiles,
            global: .globalDefaults
        )
        let performer = SwitcherRecordingPerformer()
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(bindings: ActionBindings()),
            performer: performer
        )
        return (ProfileSwitcher(catalog: loaded.catalog, dispatcher: dispatcher), dispatcher, performer)
    }

    private func reloadShortcut() throws -> CustomAction {
        CustomAction(
            title: "Reload Window",
            keys: try #require(KeyCombination(key: "r", modifiers: [.control, .option, .command]))
        )
    }

    @Test func profileBindingsApplyAfterActivation() throws {
        let (switcher, dispatcher, performer) = try makeSwitcher()
        switcher.activate(bundleIdentifier: editor)
        dispatcher.dispatch(Gesture(.down))
        dispatcher.dispatch(Gesture(.down, .up))
        dispatcher.dispatch(Gesture(.left))
        let reload = try reloadShortcut()
        #expect(performer.performed == [.builtIn(.undo), .custom(reload), .builtIn(.back)])
    }

    @Test func otherAppRestoresGlobal() throws {
        let (switcher, dispatcher, _) = try makeSwitcher()
        switcher.activate(bundleIdentifier: editor)
        let changed = switcher.activate(bundleIdentifier: "com.apple.finder")
        #expect(changed)
        #expect(dispatcher.dispatch(Gesture(.down)) == .enabled(.builtIn(.openAppMenu)))
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.builtIn(.undo)))
    }

    @Test func sameProfileTwiceDoesNotSwap() throws {
        let (switcher, dispatcher, _) = try makeSwitcher()
        #expect(switcher.activate(bundleIdentifier: editor))
        let sentinel = ActionBindings([Gesture(.left): .builtIn(.undo)])
        dispatcher.resolver.bindings = sentinel
        #expect(switcher.activate(bundleIdentifier: "COM.EXAMPLE.EDITOR") == false)
        #expect(dispatcher.resolver.bindings == sentinel)
    }

    @Test func twoAppsWithoutProfileDoNotSwap() throws {
        let (switcher, dispatcher, _) = try makeSwitcher()
        #expect(switcher.activate(bundleIdentifier: "a") == true)
        let sentinel = ActionBindings([Gesture(.left): .builtIn(.undo)])
        dispatcher.resolver.bindings = sentinel
        #expect(switcher.activate(bundleIdentifier: "b") == false)
        #expect(dispatcher.resolver.bindings == sentinel)
    }

    @Test func alternatingProfilesAlwaysApplyTheLatest() throws {
        let other = ProfileFile(
            name: "other.json",
            data: Data(#"{"formatVersion": 1, "bundleIdentifier": "com.example.other", "bindings": [{"gesture": ["up"], "action": "redo"}]}"#.utf8)
        )
        let (switcher, dispatcher, _) = try makeSwitcher(extraFiles: [other])
        let steps: [(String?, Bool, String?, ActionResolution, ActionResolution)] = [
            // (activated app, changed, active profile file, resolution of ↓, resolution of ↑)
            (editor, true, "valid_full.json", .enabled(.builtIn(.undo)), .unbound),
            ("com.example.other", true, "other.json", .enabled(.builtIn(.openAppMenu)), .enabled(.builtIn(.redo))),
            (editor, true, "valid_full.json", .enabled(.builtIn(.undo)), .unbound),
            (nil, true, nil, .enabled(.builtIn(.openAppMenu)), .unbound),
            ("com.apple.finder", false, nil, .enabled(.builtIn(.openAppMenu)), .unbound),
            ("com.example.other", true, "other.json", .enabled(.builtIn(.openAppMenu)), .enabled(.builtIn(.redo))),
        ]
        for (app, changed, source, down, up) in steps {
            #expect(switcher.activate(bundleIdentifier: app) == changed)
            #expect(switcher.activeProfile?.source == source)
            #expect(dispatcher.dispatch(Gesture(.down)) == down)
            #expect(dispatcher.dispatch(Gesture(.up)) == up)
        }
    }

    @Test func firstActivationWithNilWritesGlobal() throws {
        let (switcher, dispatcher, _) = try makeSwitcher()
        #expect(switcher.activate(bundleIdentifier: nil) == true)
        #expect(dispatcher.resolver.bindings == ActionBindings(.globalDefaults))
    }

    @Test func switchesSurviveProfileChange() throws {
        let (switcher, dispatcher, _) = try makeSwitcher()
        dispatcher.resolver.disabledActions = [.undo]
        switcher.activate(bundleIdentifier: editor)
        #expect(dispatcher.dispatch(Gesture(.down)) == .disabled(.undo))
        let reload = try reloadShortcut()
        #expect(dispatcher.dispatch(Gesture(.down, .up)) == .enabled(.custom(reload)))
    }

    @Test func activeProfileIsExposed() throws {
        let (switcher, _, _) = try makeSwitcher()
        switcher.activate(bundleIdentifier: editor)
        #expect(switcher.activeProfile?.source == "valid_full.json")
        switcher.activate(bundleIdentifier: "com.apple.finder")
        #expect(switcher.activeProfile == nil)
    }

    // MARK: - replaceGlobalBindings (system function gestures, issue #25)

    @Test func replacingTheGlobalBindingsRewritesTheBindingsOfTheActiveProfile() throws {
        let (switcher, dispatcher, performer) = try makeSwitcher()
        switcher.activate(bundleIdentifier: editor)
        let global = ActionBindings.global(defaults: .globalDefaults, systemFunctions: [.volumeUp: Gesture(.up)])
        switcher.replaceGlobalBindings(global)
        dispatcher.dispatch(Gesture(.up))
        // The profile still wins where it binds the gesture.
        dispatcher.dispatch(Gesture(.down))
        #expect(performer.performed == [.system(.volumeUp), .builtIn(.undo)])
    }

    @Test func replacingTheGlobalBindingsWithoutAProfileRewritesTheGlobalBindings() throws {
        let (switcher, dispatcher, performer) = try makeSwitcher()
        switcher.activate(bundleIdentifier: nil)
        switcher.replaceGlobalBindings(.global(defaults: .globalDefaults, systemFunctions: [.toggleMute: Gesture(.up)]))
        dispatcher.dispatch(Gesture(.up))
        #expect(performer.performed == [.system(.toggleMute)])
    }

    @Test func beforeTheFirstActivationOnlyTheCatalogChanges() throws {
        let (switcher, dispatcher, _) = try makeSwitcher()
        let before = dispatcher.resolver.bindings
        let global = ActionBindings.global(defaults: .globalDefaults, systemFunctions: [.volumeUp: Gesture(.up)])
        switcher.replaceGlobalBindings(global)
        #expect(dispatcher.resolver.bindings == before)
        #expect(switcher.catalog.globalBindings == global)
        // The first activation then uses the new global bindings.
        switcher.activate(bundleIdentifier: nil)
        #expect(dispatcher.resolver.bindings == global)
    }

    @Test func replacingTheGlobalBindingsKeepsTheSwitches() throws {
        let (switcher, dispatcher, performer) = try makeSwitcher()
        dispatcher.resolver.disabledActions = [.undo]
        switcher.activate(bundleIdentifier: nil)
        switcher.replaceGlobalBindings(.global(defaults: .globalDefaults, systemFunctions: [:]))
        #expect(dispatcher.resolver.disabledActions == [.undo])
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed.isEmpty)
    }
}

@MainActor
@Suite("ProfileSwitcher catalog replacement")
struct ProfileSwitcherCatalogTests {
    private let safari = "com.apple.Safari"

    private func safariProfile(_ bindings: [Gesture: BoundAction]) -> ActionProfile {
        ActionProfile(bundleIdentifier: "com.apple.Safari", source: "settings", bindings: ActionBindings(bindings))
    }

    private func makeSwitcher(_ catalog: ProfileCatalog) -> (ProfileSwitcher, GestureActionDispatcher) {
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(bindings: ActionBindings()),
            performer: SwitcherCatalogPerformer()
        )
        return (ProfileSwitcher(catalog: catalog, dispatcher: dispatcher), dispatcher)
    }

    @Test func newProfileForActiveAppTakesEffectAtOnce() {
        let global = ActionBindings(.globalDefaults)
        let (switcher, dispatcher) = makeSwitcher(ProfileCatalog(global: global, bundled: [], user: []))
        switcher.activate(bundleIdentifier: safari)
        let profile = safariProfile([Gesture(.down): .builtIn(.redo)])
        switcher.replaceCatalog(ProfileCatalog(global: global, bundled: [], user: [profile]))
        #expect(dispatcher.resolver.bindings == global.overlaid(with: profile.bindings))
        #expect(switcher.activeProfile == profile)
    }

    @Test func deletingActiveProfileRestoresGlobals() {
        let global = ActionBindings(.globalDefaults)
        let profile = safariProfile([Gesture(.down): .builtIn(.redo)])
        let (switcher, dispatcher) = makeSwitcher(ProfileCatalog(global: global, bundled: [], user: [profile]))
        switcher.activate(bundleIdentifier: safari)
        switcher.replaceCatalog(ProfileCatalog(global: global, bundled: [], user: []))
        #expect(dispatcher.resolver.bindings == global)
        #expect(switcher.activeProfile == nil)
    }

    @Test func beforeFirstActivateOnlyTheCatalogChanges() {
        let global = ActionBindings(.globalDefaults)
        let (switcher, dispatcher) = makeSwitcher(ProfileCatalog(global: global, bundled: [], user: []))
        let profile = safariProfile([Gesture(.down): .builtIn(.redo)])
        switcher.replaceCatalog(ProfileCatalog(global: global, bundled: [], user: [profile]))
        #expect(dispatcher.resolver.bindings == ActionBindings())
        #expect(switcher.catalog.profile(forBundleIdentifier: safari) == profile)
    }

    @Test func repeatedActivateWithoutProfileStillUsesNewestIdentifier() {
        let global = ActionBindings(.globalDefaults)
        let (switcher, dispatcher) = makeSwitcher(ProfileCatalog(global: global, bundled: [], user: []))
        switcher.activate(bundleIdentifier: safari)
        switcher.activate(bundleIdentifier: safari)
        let profile = safariProfile([Gesture(.down): .builtIn(.redo)])
        switcher.replaceCatalog(ProfileCatalog(global: global, bundled: [], user: [profile]))
        #expect(dispatcher.resolver.bindings == global.overlaid(with: profile.bindings))
    }
}

@MainActor
private final class SwitcherCatalogPerformer: GestureActionPerformer {
    func perform(_ action: BoundAction) {}
}
