import Foundation
import GestoCore
import Testing

/// Collects forwarded settings.
@MainActor
private final class ModelChangeRecorder {
    var values: [GestoSettings] = []
}

@MainActor
@Suite("SettingsModel")
struct SettingsModelTests {
    @Test("mirrors the initial store value")
    func mirrorsInitialStoreValue() {
        let storage = InMemorySettingsStorage(data: Data(#"{"gesturesEnabled":false}"#.utf8))
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.gesturesEnabled == false)
    }

    @Test("writing persists and mirrors")
    func writingPersistsAndMirrors() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.gesturesEnabled = false
        #expect(model.settings.gesturesEnabled == false)
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("onChange forwards effective changes only")
    func onChangeForwardsEffectiveChangesOnly() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.gesturesEnabled = false
        model.gesturesEnabled = false
        #expect(recorder.values == [GestoSettings(gesturesEnabled: false)])
    }

    @Test("the model is not retained through the store")
    func modelIsNotRetainedThroughStore() {
        let store = SettingsStore(storage: InMemorySettingsStorage())
        weak var weakModel: SettingsModel?
        do {
            let model = SettingsModel(store: store)
            weakModel = model
        }
        #expect(weakModel == nil)
    }

    // MARK: - Per-action switches (issue #53)

    @Test("every action is enabled by default", arguments: GestureAction.allCases)
    func actionsAreEnabledByDefault(_ action: GestureAction) {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.isActionEnabled(action))
        #expect(model[isActionEnabled: action])
    }

    @Test("setAction persists and mirrors")
    func setActionPersistsAndMirrors() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.setAction(.closeWindow, enabled: false)
        #expect(!model.isActionEnabled(.closeWindow))
        #expect(GestoSettings.decoded(from: storage.data).disabledActions == [.closeWindow])
    }

    @Test("the subscript writes through")
    func subscriptWritesThrough() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model[isActionEnabled: .undo] = false
        #expect(!model.isActionEnabled(.undo))
        model[isActionEnabled: .undo] = true
        #expect(GestoSettings.decoded(from: storage.data).disabledActions.isEmpty)
    }

    @Test("help bar on activation defaults to on")
    func helpBarOnActivationDefaultsToOn() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.showsHelpBarOnActivation == true)
    }

    @Test("writing help bar on activation persists and mirrors")
    func writingHelpBarOnActivationPersists() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.showsHelpBarOnActivation = false
        #expect(model.settings.showsHelpBarOnActivation == false)
        #expect(GestoSettings.decoded(from: storage.data).showsHelpBarOnActivation == false)
    }

    @Test("help bar on activation change is forwarded once")
    func helpBarOnActivationChangeIsForwardedOnce() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.showsHelpBarOnActivation = false
        model.showsHelpBarOnActivation = false
        #expect(recorder.values == [GestoSettings(showsHelpBarOnActivation: false)])
    }

    @Test("liquid glass defaults to on")
    func liquidGlassDefaultsToOn() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.liquidGlassEnabled == true)
    }

    @Test("writing liquid glass persists and mirrors")
    func writingLiquidGlassPersists() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.liquidGlassEnabled = false
        #expect(model.settings.liquidGlassEnabled == false)
        #expect(GestoSettings.decoded(from: storage.data).liquidGlassEnabled == false)
    }

    @Test("liquid glass change is forwarded once")
    func liquidGlassChangeIsForwardedOnce() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.liquidGlassEnabled = false
        model.liquidGlassEnabled = false
        #expect(recorder.values == [GestoSettings(liquidGlassEnabled: false)])
    }

    @Test("mirrors stored disabled actions")
    func mirrorsStoredDisabledActions() {
        let storage = InMemorySettingsStorage(data: Data(#"{"disabledActions":["undo"]}"#.utf8))
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(!model.isActionEnabled(.undo))
    }

    @Test("setAction forwards effective changes only")
    func setActionForwardsEffectiveChangesOnly() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.setAction(.redo, enabled: false)
        model.setAction(.redo, enabled: false)
        model.setAction(.redo, enabled: true)
        #expect(recorder.values == [GestoSettings(disabledActions: [.redo]), GestoSettings()])
    }

    @Test("switches survive a restart")
    func switchesSurviveARestart() {
        let storage = InMemorySettingsStorage()
        SettingsModel(store: SettingsStore(storage: storage)).setAction(.back, enabled: false)
        let restarted = SettingsModel(store: SettingsStore(storage: storage))
        #expect(!restarted.isActionEnabled(.back))
        #expect(restarted.isActionEnabled(.undo))
    }

    @Test("switches and the pause flag do not overwrite each other")
    func switchesAndPauseFlagAreIndependent() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        model.gesturesEnabled = false
        model.setAction(.undo, enabled: false)
        #expect(!model.gesturesEnabled)
        model.gesturesEnabled = true
        #expect(!model.isActionEnabled(.undo))
        #expect(model.settings == GestoSettings(gesturesEnabled: true, disabledActions: [.undo]))
    }

    @Test("rapid toggling ends in the last state and forwards each effective change")
    func rapidTogglingEndsInLastState() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        for index in 0..<100 {
            model.setAction(.redo, enabled: index % 2 == 1)
        }
        #expect(model.isActionEnabled(.redo))
        #expect(recorder.values.count == 100)
    }
}

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class RecordingActionPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

/// The wiring `AppDelegate` sets up: settings at launch and `onChange` feed the dispatcher.
@MainActor
@Suite("Settings to dispatcher wiring")
struct SettingsDispatcherWiringTests {
    private func wire(_ storage: InMemorySettingsStorage) -> (SettingsModel, GestureActionDispatcher, RecordingActionPerformer) {
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let performer = RecordingActionPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.apply(model.settings)
        model.onChange = { dispatcher.apply($0) }
        return (model, dispatcher, performer)
    }

    @Test("stored switches suppress the shortcut from the first gesture on")
    func storedSwitchesSuppressShortcut() {
        let storage = InMemorySettingsStorage(data: Data(#"{"disabledActions":["undo"]}"#.utf8))
        let (_, dispatcher, performer) = wire(storage)
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed.isEmpty)
    }

    @Test("toggling a switch takes effect on the next gesture")
    func togglingTakesEffectImmediately() {
        let (model, dispatcher, performer) = wire(InMemorySettingsStorage())
        dispatcher.dispatch(Gesture(.up, .left))
        model.setAction(.undo, enabled: false)
        dispatcher.dispatch(Gesture(.up, .left))
        model.setAction(.undo, enabled: true)
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed == [.builtIn(.undo), .builtIn(.undo)])
    }

    @Test("switching Vorwärts off disables → and keeps ←")
    func forwardSwitchDisablesOnlyForward() {
        let (model, dispatcher, performer) = wire(InMemorySettingsStorage())
        model.setAction(.forward, enabled: false)
        #expect(dispatcher.dispatch(Gesture(.right)) == .disabled(.forward))
        dispatcher.dispatch(Gesture(.left))
        #expect(performer.performed == [.builtIn(.back)])
    }

    @Test("pausing gestures leaves the switches untouched")
    func pausingKeepsSwitches() {
        let (model, dispatcher, _) = wire(InMemorySettingsStorage())
        model.setAction(.closeWindow, enabled: false)
        model.gesturesEnabled = false
        #expect(dispatcher.resolver.disabledActions == [.closeWindow])
    }

    // MARK: - launcher apps

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    @Test("setLauncherApp persists, mirrors and fires onChange")
    func setLauncherAppPersistsMirrorsAndFires() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.setLauncherApp(safari, for: .up)
        #expect(model.launcherApps[.up] == safari)
        #expect(GestoSettings.decoded(from: storage.data).launcherApps[.up] == safari)
        #expect(recorder.values.count == 1)
        #expect(recorder.values.first?.launcherApps[.up] == safari)
    }

    @Test("setLauncherApp with the same app does not fire again")
    func sameLauncherAppDoesNotFire() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        model.setLauncherApp(safari, for: .up)
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.setLauncherApp(safari, for: .up)
        #expect(recorder.values.isEmpty)
    }

    @Test("clearing a slot persists")
    func clearingASlot() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.setLauncherApp(safari, for: .left)
        model.setLauncherApp(nil, for: .left)
        #expect(model.launcherApps.isEmpty)
        #expect(GestoSettings.decoded(from: storage.data).launcherApps.isEmpty)
    }

    @Test("launcher apps survive a restart")
    func launcherAppsSurviveARestart() {
        let storage = InMemorySettingsStorage()
        SettingsModel(store: SettingsStore(storage: storage)).setLauncherApp(safari, for: .down)
        let reopened = SettingsModel(store: SettingsStore(storage: storage))
        #expect(reopened.launcherApps[.down] == safari)
    }

    // MARK: - Help bar duration (issue #28)

    @Test("help bar duration defaults to four")
    func helpBarDurationDefaultsToFour() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.helpBarDurationSeconds == 4)
    }

    @Test("writing help bar duration persists and clamps")
    func writingHelpBarDurationPersistsAndClamps() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.helpBarDurationSeconds = 20
        #expect(model.helpBarDurationSeconds == 15)
        #expect(GestoSettings.decoded(from: storage.data).helpBarDurationSeconds == 15)
    }

    @Test("help bar duration change is forwarded once")
    func helpBarDurationChangeIsForwardedOnce() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.helpBarDurationSeconds = 7
        #expect(recorder.values.count == 1)
        #expect(recorder.values.first?.helpBarDurationSeconds == 7)
    }

    // MARK: - Overlay settings (issue #177)

    @Test("overlay settings default to the documented values")
    func overlayDefaults() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.hudPosition == .bottomCenter)
        #expect(model.helpBarPosition == .bottomCenter)
        #expect(model.trailWidth == 4)
        #expect(model.trailColor == .accent)
        #expect(model.directionTolerance == 20)
    }

    @Test("writing the overlay settings persists and clamps")
    func writingOverlaySettingsPersistsAndClamps() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.hudPosition = .pointer
        model.helpBarPosition = .screen(RelativePoint(x: 100, y: 200))
        model.trailWidth = 0
        model.trailColor = .rgb(0xFF0000)
        model.directionTolerance = 200

        #expect(model.trailWidth == 1)
        #expect(model.directionTolerance == 80)
        let stored = GestoSettings.decoded(from: storage.data)
        #expect(stored.hudPosition == .pointer)
        #expect(stored.helpBarPosition == .screen(RelativePoint(x: 100, y: 200)))
        #expect(stored.trailStyle == TrailStyle(width: 1, color: .rgb(0xFF0000)))
        #expect(stored.directionTolerance == 80)
    }

    @Test("a trail width change keeps the colour and the other way round")
    func trailWidthAndColourAreIndependent() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        model.trailColor = .rgb(0x112233)
        model.trailWidth = 9
        #expect(model.trailColor == .rgb(0x112233))
        model.trailColor = .accent
        #expect(model.trailWidth == 9)
    }

    @Test("an overlay change is forwarded once and a repeat is not")
    func overlayChangeIsForwardedOnce() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.directionTolerance = 40
        model.directionTolerance = 40
        #expect(recorder.values.count == 1)
        #expect(recorder.values.first?.directionTolerance == 40)
    }

    @Test("resetting an overlay setting restores its default")
    func resettingAnOverlaySettingRestoresItsDefault() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        model.directionTolerance = 40
        model.hudPosition = .pointer
        #expect(model.isModified(.directionTolerance))
        model.reset(.directionTolerance)
        #expect(model.directionTolerance == 20)
        #expect(!model.isModified(.directionTolerance))
        #expect(model.hudPosition == .pointer)
    }

    // MARK: - Global binding edits (issue #72)

    @Test("setGlobalBinding persists, mirrors, and fires onChange once; duplicate does not fire")
    func setGlobalBindingPersistsAndFiresOnChange() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }

        let defaults = ActionMap.globalDefaults
        let gLeft = Gesture(.left)
        model.setGlobalBinding(.builtIn(.redo), for: gLeft, defaults: defaults)

        #expect(model.globalBindingOverrides[gLeft] == .bound(.builtIn(.redo)))
        #expect(GestoSettings.decoded(from: storage.data).globalBindingOverrides[gLeft] == .bound(.builtIn(.redo)))
        #expect(recorder.values.count == 1)

        // Setting same value again does not trigger onChange
        model.setGlobalBinding(.builtIn(.redo), for: gLeft, defaults: defaults)
        #expect(recorder.values.count == 1)

        // Restart survival: new SettingsStore reads the persisted value
        let newStore = SettingsStore(storage: storage)
        #expect(newStore.settings.globalBindingOverrides[gLeft] == .bound(.builtIn(.redo)))
    }

    @Test("resetAllGlobalBindings clears overrides and fires onChange once")
    func resetAllGlobalBindingsFiresOnChange() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let defaults = ActionMap.globalDefaults
        model.setGlobalBinding(.builtIn(.redo), for: Gesture(.left), defaults: defaults)

        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.resetAllGlobalBindings()

        #expect(model.globalBindingOverrides.isEmpty)
        #expect(GestoSettings.decoded(from: storage.data).globalBindingOverrides.isEmpty)
        #expect(recorder.values.count == 1)
    }

    @Test("resetGlobalBinding restores single gesture and fires onChange")
    func resetGlobalBindingRestoresAndFiresOnChange() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let defaults = ActionMap.globalDefaults
        let gLeft = Gesture(.left)
        model.setGlobalBinding(.builtIn(.redo), for: gLeft, defaults: defaults)

        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.resetGlobalBinding(for: gLeft)

        #expect(model.globalBindingOverrides.isEmpty)
        #expect(model.globalBindings(defaults: defaults).actions[gLeft] == .builtIn(.back))
        #expect(recorder.values.count == 1)
    }

    // MARK: - Global binding move (issue #71)

    @Test("moveGlobalBinding persists, mirrors, and fires onChange once; survives restart")
    func moveGlobalBindingPersistsAndFiresOnChange() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let defaults = ActionMap.globalDefaults
        let gLeft = Gesture(.left)
        let gLeftDown = Gesture(.left, .down)

        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }

        model.moveGlobalBinding(from: gLeft, to: gLeftDown, defaults: defaults)

        #expect(recorder.values.count == 1)
        #expect(model.globalBindingOverrides == [gLeft: .removed, gLeftDown: .bound(.builtIn(.back))])
        #expect(model.globalBindings(defaults: defaults).action(for: gLeftDown) == .builtIn(.back))
        #expect(model.globalBindings(defaults: defaults).action(for: gLeft) == nil)

        // Restart survival: new SettingsStore + SettingsModel reads the state
        let restartedStore = SettingsStore(storage: storage)
        let restartedModel = SettingsModel(store: restartedStore)
        #expect(restartedModel.globalBindingOverrides == [gLeft: .removed, gLeftDown: .bound(.builtIn(.back))])
        #expect(restartedModel.globalBindings(defaults: defaults).action(for: gLeftDown) == .builtIn(.back))
    }

    @Test("moveGlobalBinding refused by core fires no onChange and leaves mirror unchanged")
    func moveGlobalBindingRefusedChangesNothing() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let defaults = ActionMap.globalDefaults
        let gLeft = Gesture(.left)
        let gRight = Gesture(.right)

        let beforeSettings = model.settings
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }

        model.moveGlobalBinding(from: gLeft, to: gRight, defaults: defaults)

        #expect(recorder.values.isEmpty)
        #expect(model.settings == beforeSettings)
        #expect(GestoSettings.decoded(from: storage.data) == beforeSettings)
    }
}

@MainActor
@Suite("SettingsModel app profiles")
struct SettingsModelAppProfileTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let reserved = ["com.apple.finder"]

    private func makeModel(_ storage: InMemorySettingsStorage) -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: storage))
    }

    @Test("adding a profile persists and forwards once")
    func addPersistsOnce() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        let added = model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        #expect(added == true)
        #expect(recorder.values.count == 1)
        #expect(makeModel(storage).appProfiles.map(\.bundleIdentifier) == ["com.apple.Safari"])
    }

    @Test("adding the same app again is refused without a change")
    func refusedAddDoesNotForward() {
        let model = makeModel(InMemorySettingsStorage())
        model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        let added = model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        #expect(added == false)
        #expect(recorder.values.isEmpty)
    }

    @Test("renaming persists")
    func renamePersists() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        let renamed = model.renameAppProfile(bundleIdentifier: "com.apple.Safari", to: "Browser")
        #expect(renamed == true)
        #expect(makeModel(storage).appProfiles.first?.name == "Browser")
    }

    @Test("setting and moving a profile binding persist, one forward each")
    func bindingsPersist() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        #expect(model.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari"))
        #expect(model.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture(.up, .down), bundleIdentifier: "com.apple.Safari"))
        #expect(recorder.values.count == 2)
        let reloaded = makeModel(storage).appProfiles.first?.bindingOverrides
        #expect(reloaded == [Gesture(.up, .down): .bound(.builtIn(.undo))])
    }

    @Test("a refused move forwards nothing")
    func refusedMoveDoesNotForward() {
        let model = makeModel(InMemorySettingsStorage())
        model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        #expect(model.moveAppProfileBinding(from: Gesture(.down), to: Gesture(.up), bundleIdentifier: "com.apple.Safari") == false)
        #expect(recorder.values.isEmpty)
    }

    @Test("removing persists")
    func removePersists() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        model.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        #expect(model.removeAppProfile(bundleIdentifier: "com.apple.Safari") == true)
        #expect(makeModel(storage).appProfiles.isEmpty)
    }

    private func vsCodeBase() -> BundledProfileBase {
        let bindings = ActionBindings([
            Gesture(.down, .up): .custom(CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)),
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
        ])
        return BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: bindings
        ))
    }

    @Test("bundled profile forwarders persist, each firing onChange once")
    func bundledProfileForwardersPersist() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        let base = vsCodeBase()

        #expect(model.isBundledProfileEnabled(base) == true)
        #expect(model.bundledProfileHasChanges(base) == false)

        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }

        // 1. setBundledProfileBinding
        #expect(model.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), base: base) == true)
        #expect(recorder.values.count == 1)
        #expect(model.bundledProfileHasChanges(base) == true)
        #expect(makeModel(storage).settings.appProfiles.count == 1)

        // 2. resetBundledProfileBinding
        model.resetBundledProfileBinding(for: Gesture(.down, .up), base: base)
        #expect(recorder.values.count == 2)
        #expect(makeModel(storage).settings.appProfiles.isEmpty)

        // 3. moveBundledProfileBinding
        #expect(model.moveBundledProfileBinding(from: Gesture(.down, .up), to: Gesture(.up, .down), base: base) == true)
        #expect(recorder.values.count == 3)
        #expect(makeModel(storage).settings.appProfiles.first?.bindingOverrides[Gesture(.up, .down)] == .bound(.profileShortcut(title: "Reload Window")))

        // 4. setBundledProfileEnabled
        model.setBundledProfileEnabled(false, base: base)
        #expect(recorder.values.count == 4)
        #expect(model.isBundledProfileEnabled(base) == false)
        #expect(makeModel(storage).settings.appProfiles.first?.isEnabled == false)

        // 5. resetBundledProfile
        model.resetBundledProfile(base)
        #expect(recorder.values.count == 5)
        #expect(model.isBundledProfileEnabled(base) == true)
        #expect(makeModel(storage).settings.appProfiles.isEmpty)
    }

    @Test("refused bundled profile set or move returns false and does not fire onChange")
    func refusedBundledSetAndMoveDoNotFire() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        let base = vsCodeBase()

        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }

        // Refused set
        #expect(model.setBundledProfileBinding(.builtIn(.undo), for: Gesture([]), base: base) == false)
        #expect(recorder.values.isEmpty)

        // Refused move (unbound source)
        #expect(model.moveBundledProfileBinding(from: Gesture(.up), to: Gesture(.down), base: base) == false)
        #expect(recorder.values.isEmpty)
    }

    @Test("user shortcut mutations persist and forward")
    func userShortcutMutationsPersist() {
        let storage = InMemorySettingsStorage()
        let model = makeModel(storage)
        let keys = KeyCombination(key: "r", modifiers: [.command, .shift])!

        #expect(model.addUserShortcut(title: "Neu laden", keys: keys, id: "s1")?.title == "Neu laden")
        #expect(model.renameUserShortcut(id: "s1", to: "Neu") == true)
        #expect(model.setUserShortcutKeys(KeyCombination(key: "k", modifiers: [.control])!, forID: "s1") == true)

        let reloaded = makeModel(storage).settings.userShortcuts
        #expect(reloaded.count == 1)
        #expect(reloaded.first?.title == "Neu")
        #expect(reloaded.first?.keys == KeyCombination(key: "k", modifiers: [.control])!)

        #expect(model.removeUserShortcut(id: "s1", bundledBundleIdentifiers: []) == true)
        #expect(makeModel(storage).settings.userShortcuts.isEmpty)
    }

    @Test("disabling a site persists and normalizes it")
    func disableSitePersists() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.disableSite("WWW.Example.com") == "example.com")
        #expect(SettingsModel(store: SettingsStore(storage: storage)).settings.disabledSites == ["example.com"])
    }

    @Test("enabling a site removes it")
    func enableSiteRemoves() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        model.disableSite("example.com")
        model.enableSite("example.com")
        #expect(model.settings.disabledSites.isEmpty)
    }

    @Test("disableCurrentSite reports unreadable, added and covered")
    func disableCurrentSiteOutcomes() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.disableCurrentSite(host: nil) == .unreadable)
        #expect(model.disableCurrentSite(host: "example.com") == .added(host: "example.com"))
        #expect(model.disableCurrentSite(host: "docs.example.com") == .alreadyCovered(host: "docs.example.com"))
    }

    @Test("onChange fires only for effective site and app changes")
    func onChangeFiresOnlyOnEffectiveChange() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        _ = model.disableCurrentSite(host: "example.com")
        #expect(recorder.values.count == 1)
        _ = model.disableCurrentSite(host: "docs.example.com")
        _ = model.disableCurrentSite(host: nil)
        let app = LauncherApp(bundleIdentifier: "com.a", name: "A")!
        model.disableApp(app, reservedBundleIdentifiers: [])
        model.disableApp(app, reservedBundleIdentifiers: [])
        #expect(recorder.values.count == 2)
    }

    @Test("disabling an app persists and enabling removes it")
    func disableAppPersistsAndEnableRemoves() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let app = LauncherApp(bundleIdentifier: "com.a", name: "A")!
        #expect(model.disableApp(app, reservedBundleIdentifiers: []) == .added)
        #expect(SettingsModel(store: SettingsStore(storage: storage)).settings.disabledApps == [app])
        #expect(model.enableApp(bundleIdentifier: "COM.A") == true)
        #expect(model.settings.disabledApps.isEmpty)
    }

    @Test("a reserved app is refused and nothing is stored")
    func disableAppReserved() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let gesto = LauncherApp(bundleIdentifier: "com.gesto.app", name: "Gesto")!
        #expect(model.disableApp(gesto, reservedBundleIdentifiers: ["com.gesto.app"]) == .reserved)
        #expect(model.settings.disabledApps.isEmpty)
    }

    @Test("isModified reflects the mirror")
    func isModifiedReflectsMirror() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.isModified(.helpBar) == false)
        model.helpBarDurationSeconds = 9
        #expect(model.isModified(.helpBar))
    }

    @Test("reset persists, notifies once and clears isModified")
    func resetPersistsAndClearsModified() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let recorder = ModelChangeRecorder()
        model.liquidGlassEnabled = false
        model.onChange = { recorder.values.append($0) }
        model.reset(.liquidGlass)
        #expect(model.liquidGlassEnabled == true)
        #expect(GestoSettings.decoded(from: storage.data).liquidGlassEnabled == true)
        #expect(recorder.values.count == 1)
        #expect(model.isModified(.liquidGlass) == false)
    }

    @Test("reset on a default setting does not notify")
    func resetOnDefaultDoesNotNotify() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.reset(.gesturesEnabled)
        #expect(recorder.values.isEmpty)
    }
}

@MainActor
@Suite("SettingsModel blocked entries")
struct SettingsModelBlockedEntriesTests {
    private let watch = BlockedSite(host: "youtube.com", path: "/watch")!
    private let example = BlockedSite(host: "example.com")!
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    private func makeModel(_ storage: InMemorySettingsStorage = InMemorySettingsStorage()) -> (SettingsModel, ModelChangeRecorder) {
        let model = SettingsModel(store: SettingsStore(storage: storage))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        return (model, recorder)
    }

    @Test("addSite persists a link, mirrors it and fires onChange once; a repeat does not fire")
    func addSitePersistsLink() {
        let storage = InMemorySettingsStorage()
        let (model, recorder) = makeModel(storage)
        #expect(model.addSite(watch) == .added(watch))
        #expect(model.blockedSites == [BlockedSiteEntry(site: watch)])
        #expect(GestoSettings.decoded(from: storage.data).blockedSites == [BlockedSiteEntry(site: watch)])
        #expect(recorder.values.count == 1)

        #expect(model.addSite(watch) == .alreadyCovered(watch))
        #expect(recorder.values.count == 1)
    }

    @Test("addSite resumes a paused entry")
    func addSiteResumes() {
        let (model, recorder) = makeModel()
        model.addSite(example)
        model.setSitePaused(example, paused: true)
        recorder.values.removeAll()
        #expect(model.addSite(example) == .resumed(example))
        #expect(model.blockedSites == [BlockedSiteEntry(site: example)])
        #expect(recorder.values.count == 1)
    }

    @Test("setSitePaused persists, mirrors and fires once; an identical call and an unknown site do not fire")
    func setSitePaused() {
        let storage = InMemorySettingsStorage()
        let (model, recorder) = makeModel(storage)
        model.addSite(watch)
        recorder.values.removeAll()

        model.setSitePaused(watch, paused: true)
        #expect(model.blockedSites == [BlockedSiteEntry(site: watch, isPaused: true)])
        #expect(GestoSettings.decoded(from: storage.data).blockedSites == [BlockedSiteEntry(site: watch, isPaused: true)])
        #expect(model.settings.disabledSites.isEmpty)
        #expect(recorder.values.count == 1)

        model.setSitePaused(watch, paused: true)
        model.setSitePaused(example, paused: true)
        #expect(recorder.values.count == 1)

        model.setSitePaused(watch, paused: false)
        #expect(model.blockedSites == [BlockedSiteEntry(site: watch)])
        #expect(recorder.values.count == 2)
    }

    @Test("removeSite removes the entry and fires once; an unknown site does not fire")
    func removeSite() {
        let (model, recorder) = makeModel()
        model.addSite(watch)
        model.addSite(example)
        recorder.values.removeAll()

        model.removeSite(watch)
        #expect(model.blockedSites == [BlockedSiteEntry(site: example)])
        #expect(recorder.values.count == 1)

        model.removeSite(watch)
        #expect(recorder.values.count == 1)
    }

    @Test("setAppPaused persists, mirrors and fires once; identical and unknown calls do not fire")
    func setAppPaused() {
        let storage = InMemorySettingsStorage()
        let (model, recorder) = makeModel(storage)
        model.disableApp(safari, reservedBundleIdentifiers: [])
        recorder.values.removeAll()

        model.setAppPaused(bundleIdentifier: "COM.APPLE.SAFARI", paused: true)
        #expect(model.blockedApps == [BlockedAppEntry(app: safari, isPaused: true)])
        #expect(GestoSettings.decoded(from: storage.data).blockedApps == [BlockedAppEntry(app: safari, isPaused: true)])
        #expect(model.settings.disabledApps.isEmpty)
        #expect(recorder.values.count == 1)

        model.setAppPaused(bundleIdentifier: "com.apple.Safari", paused: true)
        model.setAppPaused(bundleIdentifier: "com.unknown", paused: true)
        #expect(recorder.values.count == 1)

        model.setAppPaused(bundleIdentifier: "com.apple.Safari", paused: false)
        #expect(model.blockedApps == [BlockedAppEntry(app: safari)])
        #expect(recorder.values.count == 2)
    }

    @Test("disableApp on a paused app resumes it")
    func disableAppResumes() {
        let (model, _) = makeModel()
        model.disableApp(safari, reservedBundleIdentifiers: [])
        model.setAppPaused(bundleIdentifier: safari.bundleIdentifier, paused: true)
        #expect(model.disableApp(safari, reservedBundleIdentifiers: []) == .resumed)
        #expect(model.settings.disabledApps == [safari])
    }

    @Test("the entries survive a restart")
    func survivesRestart() {
        let storage = InMemorySettingsStorage()
        let (model, _) = makeModel(storage)
        model.addSite(watch)
        model.addSite(example)
        model.setSitePaused(example, paused: true)
        let restarted = SettingsModel(store: SettingsStore(storage: storage))
        #expect(restarted.blockedSites == [BlockedSiteEntry(site: example, isPaused: true), BlockedSiteEntry(site: watch)])
    }

    @Test("the language preference persists and mirrors (issue #262)")
    func languagePreferencePersists() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.languagePreference == .system)
        model.languagePreference = .english
        #expect(model.settings.languagePreference == .english)
        #expect(GestoSettings.decoded(from: storage.data).languagePreference == .english)
    }

    @Test("trail effects persist and survive a restart (issues #303, #304, #306)")
    func trailEffectsPersistAndSurviveARestart() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.trailShowsGlow = false
        model.trailShowsArrow = false
        model.trailArrowScalePercent = 60
        let restarted = SettingsModel(store: SettingsStore(storage: storage))
        #expect(restarted.trailShowsGlow == false)
        #expect(restarted.trailShowsArrow == false)
        #expect(restarted.trailArrowScalePercent == 60)
        #expect(GestoSettings.decoded(from: storage.data).trailEffects
            == TrailEffects(showsGlow: false, showsArrow: false, arrowScalePercent: 60))
        model.trailArrowScalePercent = 500
        #expect(model.trailArrowScalePercent == 200)
    }

    @Test("trail effects have their defaults on a fresh install")
    func trailEffectsDefaults() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.trailShowsGlow == TrailEffects.defaultShowsGlow)
        #expect(model.trailShowsArrow == true)
        #expect(model.trailArrowScalePercent == 100)
    }
}
