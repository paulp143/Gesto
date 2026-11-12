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
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
    }

    @Test("lays out with the default bindings")
    func laysOutWithDefaultBindings() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults)
        layOut(pane)
        #expect(pane.sections.map(\.id) == ["global", "planned"])
    }

    @Test("lays out with an empty map and no planned actions")
    func laysOutWithEmptyMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: ActionMap(), planned: [])
        layOut(pane)
        #expect(pane.sections.map(\.id) == ["global"])
    }

    @Test("lays out while gestures are paused")
    func laysOutWhilePaused() {
        let settings = makeSettings()
        settings.gesturesEnabled = false
        let pane = GesturesSettingsPane(settings: settings, actionMap: .globalDefaults)
        layOut(pane)
        #expect(pane.showsPausedHint)
        settings.gesturesEnabled = true
        #expect(!pane.showsPausedHint)
    }

    @Test("sections come from the given map")
    func sectionsComeFromTheGivenMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults)
        #expect(pane.sections == GestureOverview.sections(global: .globalDefaults, planned: PlannedAction.catalog))
    }
}
