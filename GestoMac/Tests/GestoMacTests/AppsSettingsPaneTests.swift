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
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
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
        #expect(size.width <= SettingsView.windowWidth && size.height <= SettingsView.windowHeight)
    }

    @Test func laysOutWithUserProfileAndBindings() {
        let settings = makeSettings()
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        let size = layOut(makePane(settings: settings))
        #expect(size.height <= SettingsView.windowHeight)
    }

    @Test func laysOutWithBundledProfileSelected() {
        // "Finder" sorts before "Safari", so the bundled profile is the initial selection.
        let settings = makeSettings()
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        let size = layOut(makePane(settings: settings, bundled: [bundledFinder]))
        #expect(size.height <= SettingsView.windowHeight)
    }

    @Test func laysOutWithBundledProfileDisabled() {
        let settings = makeSettings()
        let base = BundledProfileBase(bundledFinder)
        settings.setBundledProfileEnabled(false, base: base)
        let size = layOut(makePane(settings: settings, bundled: [bundledFinder]))
        #expect(size.height <= SettingsView.windowHeight)
    }

    @Test func laysOutWithBundledProfileModified() {
        let settings = makeSettings()
        let base = BundledProfileBase(bundledFinder)
        _ = settings.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down), base: base)
        let size = layOut(makePane(settings: settings, bundled: [bundledFinder]))
        #expect(size.height <= SettingsView.windowHeight)
    }

    @Test func rendersTemplateRow() {
        let settings = makeSettings()
        let withTemplate = ActionProfile(
            bundleIdentifier: "com.brave.Browser",
            source: "com.brave.Browser.json",
            bindings: ActionBindings([Gesture(.up, .left): .custom(CustomAction(
                title: "Previous Tab",
                keys: KeyCombination(special: .leftArrow, modifiers: [.option, .command])!
            ))]),
            templates: ActionBindings([Gesture(.left, .down): .custom(CustomAction(
                title: "Close All Tabs",
                keys: KeyCombination(key: "w", modifiers: [.option, .command])!
            ))])
        )
        let size = layOut(makePane(settings: settings, bundled: [withTemplate]))
        #expect(size.width > 0 && size.height > 0 && size.height <= SettingsView.windowHeight)
    }
}
