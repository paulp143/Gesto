import Foundation

/// Decides whether the settings window opens on "Berechtigungen" at launch (issue #51):
/// only on the very first launch of this installation, and only if the permission is missing then.
@MainActor
struct PermissionOnboarding {
    static let firstLaunchCompletedKey = "firstLaunchCompleted"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Call once per launch, before the system permission prompt. Marks the first launch as
    /// completed in every case, so the window never opens automatically again.
    func shouldOpenPermissionsTab(isPermissionGranted: Bool) -> Bool {
        let isFirstLaunch = !defaults.bool(forKey: Self.firstLaunchCompletedKey)
        if isFirstLaunch {
            defaults.set(true, forKey: Self.firstLaunchCompletedKey)
        }
        return isFirstLaunch && !isPermissionGranted
    }
}
