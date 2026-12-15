import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("App menu settings pane")
struct AppMenuSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let mail = LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makeIcons() -> LauncherIconCache {
        LauncherIconCache(loadIcon: { _ in NSImage(size: NSSize(width: 1, height: 1)) }, fallbackIcon: { NSImage() })
    }

    /// Lays the pane out in a hosting view and returns the size it asks for.
    @discardableResult
    private func layOut(_ pane: AppMenuSettingsPane) -> CGSize {
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    @Test func laysOutWithoutApps() {
        let pane = AppMenuSettingsPane(settings: makeSettings(), icons: makeIcons(), picker: FakeApplicationPicker(), defaults: .globalDefaults)
        let size = layOut(pane)
        #expect(!pane.showsDisabledHint)
        #expect(size.height > 0)
    }

    @Test func laysOutWithAllEightApps() {
        let settings = makeSettings()
        for direction in MenuDirection.allCases { settings.setLauncherApp(safari, for: direction) }
        let pane = AppMenuSettingsPane(settings: settings, icons: makeIcons(), picker: FakeApplicationPicker(), defaults: .globalDefaults)
        let size = layOut(pane)
        #expect(settings.launcherApps.occupiedCount == 8)
        // Eight rows need more room than an empty menu.
        let emptySize = layOut(AppMenuSettingsPane(settings: makeSettings(), icons: makeIcons(), picker: FakeApplicationPicker(), defaults: .globalDefaults))
        #expect(size.height >= emptySize.height)
    }

    @Test func laysOutWithAnUnavailableApp() {
        let settings = makeSettings()
        settings.setLauncherApp(safari, for: .up)
        let icons = LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() })
        let size = layOut(AppMenuSettingsPane(settings: settings, icons: icons, picker: FakeApplicationPicker(), defaults: .globalDefaults))
        #expect(size.height > 0)
        #expect(!icons.icon(for: safari).isAvailable)
    }

    @Test func theHintShowsWhileTheMenuActionIsOff() {
        let settings = makeSettings()
        settings.setAction(.openAppMenu, enabled: false)
        let pane = AppMenuSettingsPane(settings: settings, icons: makeIcons(), picker: FakeApplicationPicker(), defaults: .globalDefaults)
        layOut(pane)
        #expect(pane.showsDisabledHint)
    }

    @Test func everyDirectionHasADistinctGermanTitle() {
        let titles = MenuDirection.allCases.map(AppMenuSettingsPane.directionTitle)
        #expect(Set(titles).count == 8)
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(AppMenuSettingsPane.directionTitle(.up) == "Oben")
        #expect(AppMenuSettingsPane.directionTitle(.downLeft) == "Unten links")
    }

    // MARK: - Intro

    @Test func introSingleGesture() {
        let text = AppMenuSettingsPane.intro(gestures: [Gesture(.down)])
        #expect(text == AppMenuSettingsPane.intro)
    }

    @Test func introMultipleGestures() {
        let text = AppMenuSettingsPane.intro(gestures: [Gesture(.down), Gesture(.left, .down)])
        #expect(text.contains("↓ oder ←↓"))
    }

    @Test func introEmptyGestures() {
        let text = AppMenuSettingsPane.intro(gestures: [])
        #expect(text == AppMenuSettingsPane.unboundIntro)
    }

    // MARK: - Model

    @Test func aPickedAppIsStoredInTheSlot() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .picked(mail))
        let model = AppMenuSettingsModel(settings: settings, picker: picker)
        model.chooseApp(for: .right)
        #expect(picker.requests == 1)
        #expect(settings.launcherApps[.right] == mail)
        #expect(model.errorMessage == nil)
    }

    @Test func anInvalidItemSetsTheMessageAndStoresNothing() {
        let settings = makeSettings()
        let model = AppMenuSettingsModel(settings: settings, picker: FakeApplicationPicker(result: .invalid))
        model.chooseApp(for: .up)
        #expect(settings.launcherApps.isEmpty)
        #expect(model.errorMessage == AppMenuSettingsModel.invalidAppMessage)
    }

    @Test func cancellingChangesNothing() {
        let settings = makeSettings()
        settings.setLauncherApp(safari, for: .up)
        let model = AppMenuSettingsModel(settings: settings, picker: FakeApplicationPicker(result: .cancelled))
        model.chooseApp(for: .up)
        #expect(settings.launcherApps[.up] == safari)
        #expect(model.errorMessage == nil)
    }

    @Test func aLaterSuccessClearsTheMessage() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .invalid)
        let model = AppMenuSettingsModel(settings: settings, picker: picker)
        model.chooseApp(for: .up)
        picker.result = .picked(safari)
        model.chooseApp(for: .up)
        #expect(model.errorMessage == nil)
        #expect(settings.launcherApps[.up] == safari)
    }

    @Test func clearingEmptiesTheSlotAndTheMessage() {
        let settings = makeSettings()
        settings.setLauncherApp(safari, for: .down)
        let model = AppMenuSettingsModel(settings: settings, picker: FakeApplicationPicker(result: .invalid))
        model.chooseApp(for: .up)
        model.clearApp(for: .down)
        #expect(settings.launcherApps.isEmpty)
        #expect(model.errorMessage == nil)
    }

    @Test func aPickIsNotLostWhenTheModelIsReleasedWhileTheDialogIsOpen() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .picked(mail))
        picker.defersCompletion = true
        var model: AppMenuSettingsModel? = AppMenuSettingsModel(settings: settings, picker: picker)
        model?.chooseApp(for: .right)
        // The pane was re-created and the old model dropped while the dialog was open.
        model = nil
        picker.finish()
        #expect(settings.launcherApps[.right] == mail)
    }

    @Test func theModelOfAMountedPaneSurvivesAParentRerender() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .invalid)
        let hosting = NSHostingController(rootView: AppMenuSettingsPane(settings: settings, icons: makeIcons(), picker: picker, defaults: .globalDefaults))
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        // Re-render with an equal pane: `@State` keeps its model, so nothing breaks and it still lays out.
        hosting.rootView = AppMenuSettingsPane(settings: settings, icons: makeIcons(), picker: picker, defaults: .globalDefaults)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(settings.launcherApps.isEmpty)
    }

    @Test("accessibility labels name the direction")
    func accessibilityLabelsNameTheDirection() {
        #expect(AppMenuSettingsPane.chooseAccessibilityLabel(.up) == "Oben: App auswählen")
        #expect(AppMenuSettingsPane.clearAccessibilityLabel(.downLeft) == "Unten links: App entfernen")
    }

    @Test("hints point to Gesten without the switch wording (issue #95)")
    func hintsPointToGestenWithoutSwitch() {
        for text in [AppMenuSettingsPane.unboundIntro, AppMenuSettingsPane.disabledHint] {
            #expect(text.contains("unter „Gesten“"))
            #expect(!text.contains("im Tab"))
            #expect(!text.contains("Schalter"))
        }
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(AppMenuSettingsPane.emptySlot == "Empty")
            #expect(AppMenuSettingsPane.chooseButton == "Choose…")
            #expect(AppMenuSettingsPane.directionTitle(.upRight) == "Top Right")
        }
    }
}
