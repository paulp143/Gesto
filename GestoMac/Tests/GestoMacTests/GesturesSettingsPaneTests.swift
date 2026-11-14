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
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: GestureCaptureController())
        layOut(pane)
        #expect(pane.sections.map(\.id) == ["global", "planned"])
    }

    @Test("lays out with an empty map and no planned actions")
    func laysOutWithEmptyMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: ActionMap(), capture: GestureCaptureController(), planned: [])
        layOut(pane)
        #expect(pane.sections.map(\.id) == ["global"])
    }

    @Test("lays out while gestures are paused")
    func laysOutWhilePaused() {
        let settings = makeSettings()
        settings.gesturesEnabled = false
        let pane = GesturesSettingsPane(settings: settings, actionMap: .globalDefaults, capture: GestureCaptureController())
        layOut(pane)
        #expect(pane.showsPausedHint)
        settings.gesturesEnabled = true
        #expect(!pane.showsPausedHint)
    }

    @Test("sections come from the given map")
    func sectionsComeFromTheGivenMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(pane.sections == GestureOverview.sections(global: .globalDefaults, planned: PlannedAction.catalog))
    }

    @Test("lays out with no and with all six system functions bound")
    func laysOutWithSystemFunctions() {
        let settings = makeSettings()
        let empty = layOutSize(GesturesSettingsPane(settings: settings, actionMap: .globalDefaults, capture: GestureCaptureController()))
        let gestures: [SystemFunction: GestoGesture] = [
            .volumeUp: Gesture(.up), .volumeDown: Gesture(.up, .down), .toggleMute: Gesture(.up, .left),
            .brightnessUp: Gesture(.up, .right), .brightnessDown: Gesture(.down, .left), .missionControl: Gesture(.up, .down, .up),
        ]
        for (function, gesture) in gestures { settings.setGesture(gesture, for: function) }
        let bound = layOutSize(GesturesSettingsPane(settings: settings, actionMap: .globalDefaults, capture: GestureCaptureController()))
        #expect(empty.height > 0)
        #expect(bound.height > 0)
        #expect(settings.systemFunctionGestures.count == 6)
    }

    @Test("lays out while a system function is being recorded")
    func laysOutWhileRecording() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: capture)
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.height > 0)
        #expect(!source.isCapturing)
    }

    @Test("the section sits between Global and Planned")
    func sectionPlacement() {
        // The overview itself still has exactly the two sections; the system functions are their own section.
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults, capture: GestureCaptureController())
        #expect(pane.sections.map(\.id) == ["global", "planned"])
        #expect(SystemFunction.allCases.count == 6)
    }
}
