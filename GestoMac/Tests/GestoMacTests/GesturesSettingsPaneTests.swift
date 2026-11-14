import AppKit
import GestoCore
import SwiftUI
import Testing
@testable import Gesto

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
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
        #expect(pane.plannedSection?.id == "planned")
    }

    @Test("lays out with an empty map and no planned actions")
    func laysOutWithEmptyMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: ActionMap(), capture: GestureCaptureController(), planned: [])
        let size = layOutSize(pane)
        #expect(size.height > 0)
        #expect(pane.plannedSection == nil)
    }

    @Test("lays out while gestures are paused")
    func laysOutWhilePaused() {
        let settings = makeSettings()
        settings.gesturesEnabled = false
        let pane = GesturesSettingsPane(settings: settings, actionMap: .globalDefaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
        #expect(pane.showsPausedHint)
        settings.gesturesEnabled = true
        #expect(!pane.showsPausedHint)
    }

    @Test("planned section comes from the given catalog")
    func plannedSectionMatchesCatalog() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: GestureCaptureController())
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
        let pane = GesturesSettingsPane(settings: settings, actionMap: defaults, capture: GestureCaptureController())
        let size = layOutSize(pane)
        #expect(size.height > 0)
    }

    @Test("lays out while recording a new binding")
    func laysOutWhileRecording() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        model.toggleRecording()
        #expect(model.isRecording)
        #expect(source.isCapturing)

        let view = Form { GlobalBindingsSection(model: model, settings: settings) }.formStyle(.grouped)
        let hosting = NSHostingController(rootView: view)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.height > 0)
        model.cancelRecording()
    }

    @Test("lays out with pending duplicate confirmation")
    func laysOutWithPendingDuplicate() {
        let capture = GestureCaptureController()
        let settings = makeSettings()
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: capture)
        model.setAction(.builtIn(.forward), for: Gesture(.left))
        #expect(model.pendingDuplicate != nil)

        let view = Form { GlobalBindingsSection(model: model, settings: settings) }.formStyle(.grouped)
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

        let view = Form { GlobalBindingsSection(model: model, settings: settings) }.formStyle(.grouped)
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
        let pane = GesturesSettingsPane(settings: settings, actionMap: defaults, capture: GestureCaptureController())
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
        let pane = GesturesSettingsPane(settings: settings, actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(layOutSize(pane).height > 0)
    }

    @Test("lays out with an empty own shortcut list")
    func laysOutWithoutUserShortcuts() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(layOutSize(pane).height > 0)
    }
}
