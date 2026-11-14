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
func makeTestSettingsDependencies() -> SettingsDependencies {
    SettingsDependencies(
        status: GestureStatusModel(),
        settings: SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage())),
        launchAtLogin: LaunchAtLoginModel(service: FakeLoginItemService()),
        actionMap: .globalDefaults,
        openAccessibilitySettings: {},
        launcherIcons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() }),
        applicationPicker: FakeApplicationPicker()
    )
}
