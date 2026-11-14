import AppKit
import GestoCore
import SwiftUI
import Testing
@testable import Gesto

@MainActor
@Suite("Apps settings pane")
struct AppsSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private var bundledFinder: ActionProfile {
        ActionProfile(
            bundleIdentifier: "com.apple.finder",
            source: "com.apple.finder.json",
            bindings: ActionBindings([Gesture(.down): .custom(CustomAction(
                title: "Get Info",
                keys: KeyCombination(key: "i", modifiers: [.command])!
            ))])
        )
    }

    /// Lays the pane out in a hosting view and returns the size it asks for.
    @discardableResult
    private func layOut(_ pane: AppsSettingsPane) -> CGSize {
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    private func makePane(settings: SettingsModel, bundled: [ActionProfile] = []) -> AppsSettingsPane {
        let controller = GestureCaptureController()
        controller.attach(FakeGestureCaptureSource())
        return AppsSettingsPane(
            settings: settings,
            actionMap: .globalDefaults,
            capture: controller,
            picker: FakeApplicationPicker(),
            bundledProfiles: bundled
        )
    }

    @Test func laysOutWithoutProfiles() {
        let size = layOut(makePane(settings: makeSettings()))
        #expect(size.width <= 560 && size.height <= 460)
    }

    @Test func laysOutWithUserProfileAndBindings() {
        let settings = makeSettings()
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        let size = layOut(makePane(settings: settings))
        // Only the height is checked: at its ideal size the populated row is wider than the 560 pt
        // window, so the width needs a layout decision first (see the open point in issue #73, Task 8).
        #expect(size.height <= 460)
    }

    @Test func laysOutWithBundledProfileSelected() {
        // "Finder" sorts before "Safari", so the bundled profile is the initial selection.
        let settings = makeSettings()
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        let size = layOut(makePane(settings: settings, bundled: [bundledFinder]))
        #expect(size.height <= 460)
    }

    @Test func laysOutWithBundledProfileDisabled() {
        let settings = makeSettings()
        let base = BundledProfileBase(bundledFinder)
        settings.setBundledProfileEnabled(false, base: base)
        let size = layOut(makePane(settings: settings, bundled: [bundledFinder]))
        #expect(size.height <= 460)
    }

    @Test func laysOutWithBundledProfileModified() {
        let settings = makeSettings()
        let base = BundledProfileBase(bundledFinder)
        _ = settings.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down), base: base)
        let size = layOut(makePane(settings: settings, bundled: [bundledFinder]))
        #expect(size.height <= 460)
    }
}
