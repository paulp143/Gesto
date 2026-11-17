import Foundation

/// One-time tutorial flag per installation (issue #98). Version-independent key, stored locally
/// in UserDefaults; nothing leaves the Mac. Set when the tutorial is completed or skipped.
@MainActor
struct TutorialOnboarding {
    static let finishedKey = "tutorialFinished"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// `true` once the tutorial was completed or skipped on this installation.
    var isFinished: Bool {
        defaults.bool(forKey: Self.finishedKey)
    }

    /// `true` only if the permission is granted and the tutorial never ended. No side effect.
    func shouldStart(isPermissionGranted: Bool) -> Bool {
        isPermissionGranted && !isFinished
    }

    /// Sets the flag. Idempotent; a restarted tutorial (issue #103) that ends again changes nothing.
    func markFinished() {
        defaults.set(true, forKey: Self.finishedKey)
    }
}
