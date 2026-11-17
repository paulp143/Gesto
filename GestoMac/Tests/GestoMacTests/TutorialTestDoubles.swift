import AppKit
import GestoCore

/// Dependencies for tutorial window tests: in-memory settings, blank icons, a fake picker.
@MainActor
func makeTestTutorialDependencies(
    settings: SettingsModel = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage())),
    picker: any ApplicationPicker = FakeApplicationPicker(),
    openSettings: @escaping @MainActor (SettingsTab) -> Void = { _ in }
) -> TutorialDependencies {
    TutorialDependencies(
        settings: settings,
        launcherIcons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() }),
        applicationPicker: picker,
        openSettings: openSettings
    )
}

/// Tutorial window fake: counts shows and closes; `close()` fires `onClose` once like AppKit.
@MainActor
final class FakeTutorialWindow: TutorialWindowHandle {
    var onClose: (@MainActor () -> Void)?
    var onKeyChange: (@MainActor (Bool) -> Void)?
    private(set) var showCount = 0
    private(set) var closeCount = 0

    func show() {
        showCount += 1
    }

    func close() {
        closeCount += 1
        fireClose()
    }

    /// Red close button or ⌘W.
    func simulateUserClose() {
        fireClose()
    }

    /// The window became or resigned key.
    func sendKey(_ isKey: Bool) {
        onKeyChange?(isKey)
    }

    private func fireClose() {
        let callback = onClose
        onClose = nil
        callback?()
    }
}

@MainActor
final class FakeTutorialWindowFactory: TutorialWindowFactory {
    private(set) var windows: [FakeTutorialWindow] = []
    var makeCount: Int { windows.count }
    var last: FakeTutorialWindow? { windows.last }

    func makeWindow(model: TutorialModel) -> any TutorialWindowHandle {
        let window = FakeTutorialWindow()
        windows.append(window)
        return window
    }
}
