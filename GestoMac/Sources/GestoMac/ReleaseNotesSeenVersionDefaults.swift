import Foundation
import GestoCore

/// Stores the last seen release notes version in UserDefaults (issue #242). Not main-actor isolated, so it
/// conforms to the isolation-free store protocol; it is only used on the main actor.
struct UserDefaultsReleaseNotesStore: ReleaseNotesSeenVersionStore {
    static let lastSeenKey = "releaseNotesLastSeenVersion"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// `nil` for a missing value, a value with a "v" prefix or any other text that is not a version.
    func loadLastSeen() -> ReleaseVersion? {
        guard let text = defaults.string(forKey: Self.lastSeenKey), !text.hasPrefix("v") else { return nil }
        return ReleaseVersion(text)
    }

    @discardableResult
    func saveLastSeen(_ version: ReleaseVersion) -> Bool {
        defaults.set(version.description, forKey: Self.lastSeenKey)
        return true
    }

    /// Whether Gesto ran before this launch, read from the first launch flag. Must be read before
    /// `PermissionOnboarding` sets that flag (AppDelegate). Main-actor isolated because `PermissionOnboarding` is.
    @MainActor
    static func hasPriorInstallation(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: PermissionOnboarding.firstLaunchCompletedKey)
    }
}
