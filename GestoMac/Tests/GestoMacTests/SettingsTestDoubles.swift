import AppKit
import Foundation
import GestoCore

/// In-memory `SettingsStorage` for Mac tests.
@MainActor
final class InMemorySettingsStorage: SettingsStorage {
    var data: Data?

    init(data: Data? = nil) {
        self.data = data
    }

    func loadSettingsData() -> Data? {
        data
    }

    func saveSettingsData(_ data: Data) {
        self.data = data
    }
}

/// Error thrown by test doubles.
struct TestError: Error {}

/// Runs `body` with a fresh, isolated UserDefaults suite and removes it afterwards.
@MainActor
func withTestDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let suiteName = "GestoTests.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: suiteName) else {
        preconditionFailure("Could not create UserDefaults suite \(suiteName)")
    }
    defer { defaults.removePersistentDomain(forName: suiteName) }
    try body(defaults)
}

/// `LoginItemService` whose state the test controls. `register()`/`unregister()` first apply the
/// configured result status, then throw the configured error (like SMAppService, which can
/// register and still report requiresApproval as an error).
@MainActor
final class FakeLoginItemService: LoginItemService {
    var status: LoginItemStatus = .disabled
    var statusAfterRegister: LoginItemStatus = .enabled
    var statusAfterUnregister: LoginItemStatus = .disabled
    var registerError: (any Error)?
    var unregisterError: (any Error)?
    private(set) var registerCount = 0
    private(set) var unregisterCount = 0
    private(set) var openCount = 0

    func register() throws {
        registerCount += 1
        status = statusAfterRegister
        if let registerError { throw registerError }
    }

    func unregister() throws {
        unregisterCount += 1
        status = statusAfterUnregister
        if let unregisterError { throw unregisterError }
    }

    func openSystemSettings() {
        openCount += 1
    }
}

/// Dependencies for settings window tests: in-memory settings, fake login item, no-op action.
@MainActor
func makeTestSettingsDependencies(
    profileApplicationPicker: any ApplicationPicker = FakeApplicationPicker(),
    bundledProfiles: @escaping @MainActor () -> [ActionProfile] = { [] },
    startTutorial: @escaping @MainActor () -> Void = {},
    blockedApplicationPicker: any ApplicationPicker = FakeApplicationPicker(),
    currentSiteHost: @escaping @MainActor () -> String? = { nil },
    ownBundleIdentifier: String? = "com.gesto.app",
    updateCheck: UpdateCheckModel? = nil,
    appVersion: AppVersionDetails = AppVersionDetails(name: "Gesto", version: "1.0.0", build: "1"),
    openURL: @escaping @MainActor (URL) -> Void = { _ in },
    showReleaseNotes: @escaping @MainActor () -> Void = {}
) -> SettingsDependencies {
    let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    // Without an explicit model the update check answers 404 from a fake; tests never use the network.
    let updateCheck = updateCheck ?? UpdateCheckModel(
        controller: UpdateCheckController(
            currentVersion: ReleaseVersion(major: 1, minor: 0, patch: 0),
            transport: FakeReleaseFeedTransport(result: .success(
                ReleaseFeedResponse(statusCode: 404, body: Data(), rateLimitRemaining: nil)
            )),
            isEnabled: { settings.checksForUpdates }
        ),
        install: makeTestInstallModel(),
        openURL: { _ in }
    )
    let statistics = StatisticsSettingsModel(delete: {}, onDeleted: {})
    return SettingsDependencies(
        status: GestureStatusModel(),
        settings: settings,
        gestureTrigger: GestureTriggerRows(
            settings: settings, driver: TriggerRecorderDriver(install: { _ in NSObject() }, remove: { _ in })
        ),
        language: LanguageSettingsModel(settings: settings, launchPreference: .system, restart: {}),
        launchAtLogin: LaunchAtLoginModel(service: FakeLoginItemService()),
        actionMap: .globalDefaults,
        openAccessibilitySettings: {},
        launcherIcons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() }),
        applicationPicker: FakeApplicationPicker(),
        gestureCapture: GestureCaptureController(),
        gestureDialog: GestureDialogPresence(),
        profileApplicationPicker: profileApplicationPicker,
        bundledProfiles: bundledProfiles,
        startTutorial: startTutorial,
        blockedApplicationPicker: blockedApplicationPicker,
        currentSiteHost: currentSiteHost,
        ownBundleIdentifier: ownBundleIdentifier,
        updateCheck: updateCheck,
        statistics: statistics,
        appVersion: appVersion,
        openURL: openURL,
        showReleaseNotes: showReleaseNotes
    )
}

/// A capture source that records what the controller asks for and delivers results on demand.
@MainActor
final class FakeGestureCaptureSource: GestureCaptureSource {
    var canCapture = true
    private(set) var isCapturing = false
    private(set) var beginCount = 0
    private(set) var cancelCount = 0
    private var handler: (@MainActor (GestureCapture) -> Void)?

    func beginCapture(_ completion: @escaping @MainActor (GestureCapture) -> Void) {
        beginCount += 1
        isCapturing = true
        handler = completion
    }

    func cancelCapture() {
        cancelCount += 1
        isCapturing = false
        handler = nil
    }

    /// Delivers `capture` to the pending handler, like the tap does at the end of a stroke.
    func deliver(_ capture: GestureCapture) {
        let pending = handler
        handler = nil
        isCapturing = false
        pending?(capture)
    }
}

/// Records installs and removes, and lets tests send key events like the local monitor (issue #75).
@MainActor
final class FakeShortcutKeyDriver {
    private(set) var installCount = 0
    private(set) var removeCount = 0
    var failsToInstall = false
    private var handler: (@MainActor (ShortcutKeyEvent) -> Bool)?
    /// Handler of every install, in order, kept after removal to simulate late events.
    private var installedHandlers: [@MainActor (ShortcutKeyEvent) -> Bool] = []

    var isInstalled: Bool { handler != nil }

    var driver: ShortcutKeyDriver {
        ShortcutKeyDriver(
            install: { [self] handler in
                guard !failsToInstall else { return nil }
                installCount += 1
                self.handler = handler
                self.installedHandlers.append(handler)
                return NSObject()
            },
            remove: { [self] _ in
                removeCount += 1
                handler = nil
            }
        )
    }

    /// Sends `event` like the monitor; returns whether it was swallowed. `false` while not installed.
    @discardableResult
    func send(_ event: ShortcutKeyEvent) -> Bool {
        handler?(event) ?? false
    }

    /// Sends `event` to the handler of the most recent install, even after its removal (a late event).
    @discardableResult
    func sendLate(_ event: ShortcutKeyEvent) -> Bool {
        installedHandlers.last?(event) ?? false
    }

    /// Sends `event` to the handler of install number `index` (0 is the first install), even after removal.
    @discardableResult
    func sendFromInstall(_ index: Int, _ event: ShortcutKeyEvent) -> Bool {
        installedHandlers[index](event)
    }
}
