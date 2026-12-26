import AppKit
import GestoCore
import SwiftUI
import Testing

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
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.detailWidth, height: SettingsView.windowHeight)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    private func makePane(settings: SettingsModel, bundled: [ActionProfile] = []) -> AppsSettingsPane {
        let controller = GestureCaptureController()
        controller.attach(FakeGestureCaptureSource())
        return AppsSettingsPane(
            settings: settings,
            gestureDialog: GestureDialogPresence(),
            actionMap: .globalDefaults,
            capture: controller,
            picker: FakeApplicationPicker(),
            bundledProfiles: bundled
        )
    }

    @Test func laysOutWithoutProfiles() {
        let size = layOut(makePane(settings: makeSettings()))
        #expect(size.width <= SettingsView.detailWidth && size.height <= SettingsView.windowHeight)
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

    @Test func endInteractionsCancelsRecordingAndDuplicate() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])

        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: capture,
            picker: FakeApplicationPicker(),
            bundledProfiles: []
        )
        settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down), bundleIdentifier: "com.apple.Safari")
        model.select("com.apple.safari")
        model.toggleRecording(for: .row(Gesture(.down)))
        #expect(model.isRecording)
        #expect(source.isCapturing)

        AppsSettingsPane.endInteractions(model: model)
        #expect(!model.isRecording)
        #expect(source.cancelCount == 1)
        #expect(!source.isCapturing)

        settings.setAppProfileBinding(.builtIn(.redo), for: Gesture(.up), bundleIdentifier: "com.apple.Safari")
        model.setAction(.builtIn(.undo), for: Gesture(.up))
        #expect(model.pendingDuplicate != nil)

        AppsSettingsPane.endInteractions(model: model)
        #expect(model.pendingDuplicate == nil)
    }

    @Test func endInteractionsEndsTheNewGestureDialog() {
        let settings = makeSettings()
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: GestureCaptureController(),
            picker: FakeApplicationPicker(),
            bundledProfiles: []
        )
        model.select("com.apple.safari")
        let picker = FakeApplicationPicker(result: .picked(.finder))
        picker.defersCompletion = true
        let keys = FakeShortcutKeyDriver()
        let newGesture = NewGestureModel(
            scope: .userProfile(bundleIdentifier: "com.apple.safari"),
            settings: settings, defaults: .globalDefaults, appPicker: picker, driver: keys.driver
        )
        newGesture.pickApp()
        let recording = NewGestureModel(
            scope: .global, settings: settings, defaults: .globalDefaults,
            appPicker: FakeApplicationPicker(), driver: keys.driver
        )
        recording.toggleRecording()
        #expect(keys.isInstalled)

        AppsSettingsPane.endInteractions(model: model, newGesture: newGesture)
        picker.finish()
        #expect(newGesture.action == nil)
    }

    @Test func endInteractionsDoesNotCancelForeignCapture() {
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let settings = makeSettings()

        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: capture,
            picker: FakeApplicationPicker(),
            bundledProfiles: []
        )

        #expect(capture.beginCapture { _ in })
        #expect(source.isCapturing)

        AppsSettingsPane.endInteractions(model: model)
        #expect(source.cancelCount == 0)
        #expect(source.isCapturing)
        capture.cancelCapture()
    }

    @Test func laysOutWhileInactive() {
        let settings = makeSettings()
        let pane = makePane(settings: settings).environment(\.isSettingsPaneActive, false)
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.detailWidth, height: SettingsView.windowHeight)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.height > 0)
    }
}
