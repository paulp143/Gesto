import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Gestures settings pane")
struct GesturesSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func layOut(_ pane: GesturesSettingsPane) {
        _ = layOutSize(pane)
    }

    private func layOutSize(_ pane: GesturesSettingsPane) -> CGSize {
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    @Test("lays out with the default bindings")
    func laysOutWithDefaultBindings() {
        let pane = GesturesSettingsPane(settings: makeSettings(), gestureDialog: GestureDialogPresence(), actionMap: .globalDefaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
        #expect(pane.plannedSection?.id == "planned")
    }

    @Test("lays out with an empty map and no planned actions")
    func laysOutWithEmptyMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), gestureDialog: GestureDialogPresence(), actionMap: ActionMap(), capture: GestureCaptureController(), planned: [])
        let size = layOutSize(pane)
        #expect(size.height > 0)
        #expect(pane.plannedSection == nil)
    }

    @Test("lays out while gestures are paused")
    func laysOutWhilePaused() {
        let settings = makeSettings()
        settings.gesturesEnabled = false
        let pane = GesturesSettingsPane(settings: settings, gestureDialog: GestureDialogPresence(), actionMap: .globalDefaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
        #expect(pane.showsPausedHint)
        settings.gesturesEnabled = true
        #expect(!pane.showsPausedHint)
    }

    @Test("planned section comes from the given catalog")
    func plannedSectionMatchesCatalog() {
        let pane = GesturesSettingsPane(settings: makeSettings(), gestureDialog: GestureDialogPresence(), actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(pane.plannedSection == GestureOverview.plannedSection(PlannedAction.catalog))
    }

    @Test("lays out with rows in every state: standard, changed, added, removed, missingShortcut")
    func laysOutWithRowsInEveryState() {
        let storage = InMemorySettingsStorage()
        storage.data = Data(#"{"globalBindingOverrides":[{"gesture":["up","right","down"],"userShortcut":"missing-id"}]}"#.utf8)
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let defaults = ActionMap.globalDefaults
        settings.setGlobalBinding(.builtIn(.redo), for: Gesture(.left), defaults: defaults) // changed
        settings.setGlobalBinding(nil, for: Gesture(.down), defaults: defaults) // removed
        settings.setGlobalBinding(.system(.volumeUp), for: Gesture(.down, .up), defaults: defaults) // added
        let pane = GesturesSettingsPane(settings: settings, gestureDialog: GestureDialogPresence(), actionMap: defaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
    }

    @Test("lays out with pending duplicate confirmation")
    func laysOutWithPendingDuplicate() {
        let capture = GestureCaptureController()
        let settings = makeSettings()
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        model.setAction(.builtIn(.forward), for: Gesture(.left))
        #expect(model.pendingDuplicate != nil)

        let view = Form { GlobalBindingsSection(model: model, settings: settings, onNewGesture: {}) }.formStyle(.grouped)
        let hosting = NSHostingController(rootView: view)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.height > 0)
        model.cancelDuplicate()
    }

    // MARK: - Row re-recording layout (issue #71)

    @Test("lays out while a row is being recorded")
    func laysOutWhileRowIsBeingRecorded() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        model.toggleRecording(for: .row(Gesture(.left)))
        #expect(model.recordingTarget == .row(Gesture(.left)))

        let view = Form { GlobalBindingsSection(model: model, settings: settings, onNewGesture: {}) }.formStyle(.grouped)
        let hosting = NSHostingController(rootView: view)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.height > 0)
        model.cancelRecording()
    }

    @Test("lays out after a re-recorded default")
    func laysOutAfterReRecordedDefault() {
        let settings = makeSettings()
        let defaults = ActionMap.globalDefaults
        settings.moveGlobalBinding(from: Gesture(.left), to: Gesture(.left, .down), defaults: defaults)
        let pane = GesturesSettingsPane(settings: settings, gestureDialog: GestureDialogPresence(), actionMap: defaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
    }

    @Test("lays out with own shortcuts in the list")
    func laysOutWithUserShortcuts() {
        let settings = makeSettings()
        settings.addUserShortcut(
            title: "Neu laden",
            keys: KeyCombination(key: "r", modifiers: [.command, .shift])!,
            id: "s1"
        )
        let pane = GesturesSettingsPane(settings: settings, gestureDialog: GestureDialogPresence(), actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(layOutSize(pane).height > 0)
    }

    @Test("lays out with an empty own shortcut list")
    func laysOutWithoutUserShortcuts() {
        let pane = GesturesSettingsPane(settings: makeSettings(), gestureDialog: GestureDialogPresence(), actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(layOutSize(pane).height > 0)
    }

    // MARK: Quit confirmation row (issue #77)

    private func layOutGlobalSection(settings: SettingsModel, model: GlobalBindingsSettingsModel) -> CGSize {
        let view = Form { GlobalBindingsSection(model: model, settings: settings, onNewGesture: {}) }.formStyle(.grouped)
        let hosting = NSHostingController(rootView: view)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    private func makeQuitModel(settings: SettingsModel) -> GlobalBindingsSettingsModel {
        GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: GestureCaptureController())
    }

    @Test("lays out with the confirmation row")
    func paneLaysOutWithQuitConfirmation() {
        let settings = makeSettings()
        let size = layOutGlobalSection(settings: settings, model: makeQuitModel(settings: settings))
        #expect(size.height > 0)
    }

    @Test("lays out with the confirmation row switched off")
    func paneLaysOutWithQuitConfirmationOff() {
        let settings = makeSettings()
        let model = makeQuitModel(settings: settings)
        model.setQuitConfirmationEnabled(false)
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
    }

    @Test("lays out when the quit gesture is removed")
    func paneLaysOutWhenQuitGestureRemoved() {
        let settings = makeSettings()
        let model = makeQuitModel(settings: settings)
        model.removeBinding(for: Gesture(.up, .down, .up, .left))
        #expect(model.quitConfirmationAnchor == nil)
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
    }

    @Test("lays out while recording quit confirmation")
    func paneLaysOutWhileRecordingQuitConfirmation() {
        let settings = makeSettings()
        let capture = GestureCaptureController()
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        model.toggleQuitConfirmationRecording()
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
    }

    @Test("lays out with quit confirmation hint")
    func paneLaysOutWithQuitConfirmationHint() {
        let settings = makeSettings()
        let model = makeQuitModel(settings: settings)
        model.setAction(.builtIn(.quitApp), for: QuitConfirmation.defaultGesture)
        #expect(model.hint?.isError == true)
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
    }

    @Test("lays out with activate-app binding")
    func paneLaysOutWithActivateAppBinding() {
        let settings = makeSettings()
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        settings.setGlobalBinding(.activateApp(safari), for: Gesture(.up, .down), defaults: .globalDefaults)
        let model = makeQuitModel(settings: settings)
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
    }

    @Test("endInteractions cancels recordings and releases capture")
    func endInteractionsCancelsRecordingsAndReleasesCapture() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        let globalBindings = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        globalBindings.toggleRecording(for: .row(Gesture(.left)))
        #expect(globalBindings.isRecording)
        #expect(source.isCapturing)

        let fakeDriver = FakeShortcutKeyDriver()
        let userShortcuts = UserShortcutsSettingsModel(
            settings: settings,
            bundledBundleIdentifiers: [],
            driver: fakeDriver.driver
        )
        userShortcuts.toggleRecording(for: .draft)
        #expect(userShortcuts.isRecording)
        #expect(fakeDriver.isInstalled)

        GesturesSettingsPane.endInteractions(globalBindings: globalBindings, userShortcuts: userShortcuts)

        #expect(!globalBindings.isRecording)
        #expect(!userShortcuts.isRecording)
        #expect(source.cancelCount == 1)
        #expect(!source.isCapturing)
        #expect(!fakeDriver.isInstalled)
    }

    @Test("endInteractions cancels pending dialogs")
    func endInteractionsCancelsPendingDialogs() {
        let capture = GestureCaptureController()
        let settings = makeSettings()
        let globalBindings = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        globalBindings.setAction(.builtIn(.forward), for: Gesture(.left))
        #expect(globalBindings.pendingDuplicate != nil)

        let fakeDriver = FakeShortcutKeyDriver()
        var counter = 0
        let userShortcuts = UserShortcutsSettingsModel(
            settings: settings,
            bundledBundleIdentifiers: [],
            driver: fakeDriver.driver,
            makeID: {
                counter += 1
                return "s\(counter)"
            }
        )
        userShortcuts.draftTitle = "Neu laden"
        userShortcuts.toggleRecording(for: .draft)
        fakeDriver.send(.key(character: "r", modifiers: [.command, .shift]))
        userShortcuts.addDraft()
        settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        userShortcuts.requestDelete(id: "s1")
        #expect(userShortcuts.pendingDeletion != nil)

        GesturesSettingsPane.endInteractions(globalBindings: globalBindings, userShortcuts: userShortcuts)

        #expect(globalBindings.pendingDuplicate == nil)
        #expect(userShortcuts.pendingDeletion == nil)
    }

    @Test("endInteractions does not cancel foreign capture")
    func endInteractionsDoesNotCancelForeignCapture() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        let globalBindings = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        let userShortcuts = UserShortcutsSettingsModel(settings: settings, bundledBundleIdentifiers: [])

        _ = capture.beginCapture { _ in }
        #expect(source.isCapturing)

        GesturesSettingsPane.endInteractions(globalBindings: globalBindings, userShortcuts: userShortcuts)

        #expect(source.cancelCount == 0)
        #expect(source.isCapturing)
    }

    @Test("endInteractions cancels quit confirmation and row recordings")
    func endInteractionsCancelsQuitConfirmationAndRowRecordings() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        let globalBindings = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        globalBindings.toggleQuitConfirmationRecording()
        #expect(globalBindings.isRecordingQuitConfirmation)

        let fakeDriver = FakeShortcutKeyDriver()
        var counter = 0
        let userShortcuts = UserShortcutsSettingsModel(
            settings: settings,
            bundledBundleIdentifiers: [],
            driver: fakeDriver.driver,
            makeID: {
                counter += 1
                return "s\(counter)"
            }
        )
        userShortcuts.draftTitle = "Test"
        userShortcuts.toggleRecording(for: .draft)
        fakeDriver.send(.key(character: "t", modifiers: [.command]))
        userShortcuts.addDraft()
        userShortcuts.toggleRecording(for: .row("s1"))
        #expect(userShortcuts.isRecording)

        GesturesSettingsPane.endInteractions(globalBindings: globalBindings, userShortcuts: userShortcuts)

        #expect(!globalBindings.isRecordingQuitConfirmation)
        #expect(!globalBindings.isRecording)
        #expect(!userShortcuts.isRecording)
        #expect(!source.isCapturing)
        #expect(!fakeDriver.isInstalled)
    }

    @Test("ending the tab's interactions ends the new gesture dialog")
    func endInteractionsEndsTheNewGestureDialog() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .picked(.finder))
        picker.defersCompletion = true
        let keys = FakeShortcutKeyDriver()
        let newGesture = NewGestureModel(scope: .global, settings: settings, defaults: .globalDefaults, appPicker: picker, driver: keys.driver)
        newGesture.pickApp()
        let recording = NewGestureModel(
            scope: .global, settings: settings, defaults: .globalDefaults,
            appPicker: FakeApplicationPicker(), driver: keys.driver
        )
        recording.toggleRecording()
        #expect(keys.isInstalled)
        GesturesSettingsPane.endInteractions(
            globalBindings: makeQuitModel(settings: settings),
            userShortcuts: UserShortcutsSettingsModel(settings: settings, bundledBundleIdentifiers: []),
            newGesture: newGesture
        )
        picker.finish()
        #expect(newGesture.action == nil)
    }

    @Test("lays out while inactive")
    func laysOutWhileInactive() {
        let settings = makeSettings()
        let pane = GesturesSettingsPane(
            settings: settings,
            gestureDialog: GestureDialogPresence(),
            actionMap: .globalDefaults,
            capture: GestureCaptureController(),
            bundledBundleIdentifiers: []
        ).environment(\.isSettingsPaneActive, false)
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 720, height: 500)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.width > 0)
        #expect(hosting.view.fittingSize.height > 0)
    }

    // MARK: Gesture grid (issue #95)

    @Test("grid lays out with a disabled action card")
    func gridLaysOutWithDisabledActionCard() {
        let settings = makeSettings()
        settings.setAction(.back, enabled: false)
        #expect(layOutGlobalSection(settings: settings, model: makeQuitModel(settings: settings)).height > 0)
    }

    @Test("grid lays out with a removed default card")
    func gridLaysOutWithRemovedDefaultCard() {
        let settings = makeSettings()
        let model = makeQuitModel(settings: settings)
        model.removeBinding(for: Gesture(.left))
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
    }

    @Test("grid lays out while a card records")
    func gridLaysOutWhileRecording() {
        let settings = makeSettings()
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        model.toggleRecording(for: .row(Gesture(.left)))
        #expect(model.isRecording)
        #expect(model.recordingTarget == .row(Gesture(.left)))
        #expect(source.isCapturing)
        #expect(layOutGlobalSection(settings: settings, model: model).height > 0)
        model.cancelRecording()
    }

    @Test("grid symbols exist")
    func gridSymbolsExist() {
        let names = [
            GlobalBindingsSettingsModel.gridSectionSymbol,
            GlobalBindingsSettingsModel.quitConfirmationSectionSymbol,
            GlobalBindingsSettingsModel.newCardSymbol,
            "clock",
            "keyboard",
            "xmark",
            SettingsResetButton.systemImage,
        ]
        for name in names {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
        }
    }

    @Test("paused hint no longer mentions switches")
    func pausedHintHasNoSwitch() {
        #expect(!GesturesSettingsPane.pausedHint.contains("Schalter"))
    }

    // MARK: Pane wiring (issue #95 review)

    @Test("leaving the tab cancels an armed row recording")
    func leavingTheTabCancelsRecording() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        let pane = GesturesSettingsPane(
            settings: settings,
            gestureDialog: GestureDialogPresence(),
            actionMap: .globalDefaults,
            capture: capture,
            globalBindings: model
        )
        let activity = PaneActivity()
        let hosting = NSHostingController(rootView: PaneActivityHarness(pane: pane, activity: activity))
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()

        model.toggleRecording(for: .row(Gesture(.left)))
        #expect(source.isCapturing)

        activity.isActive = false
        let deadline = Date(timeIntervalSinceNow: 2)
        while source.isCapturing, Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            hosting.view.layoutSubtreeIfNeeded()
        }
        #expect(!source.isCapturing)
        #expect(!model.isRecording)
    }

    @Test("the search texts are the shared German texts (issue #177)")
    func searchTextsAreShared() {
        #expect(GesturesSettingsPane.searchPrompt == "Gesten suchen (z. B. ↓→, rechts, Zurück)")
        #expect(GesturesSettingsPane.noResultsText == "Keine passenden Gesten")
    }
}

/// Drives `isSettingsPaneActive` the way the settings window does when the tab is left.
@MainActor
@Observable
private final class PaneActivity {
    var isActive = true
}

private struct PaneActivityHarness: View {
    let pane: GesturesSettingsPane
    let activity: PaneActivity

    var body: some View {
        pane.environment(\.isSettingsPaneActive, activity.isActive)
    }
}
