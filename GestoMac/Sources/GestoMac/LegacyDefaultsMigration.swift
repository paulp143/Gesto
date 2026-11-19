import Foundation

/// One-time copy of the settings stored under the old bundle identifier (issue #125).
///
/// Gesto switched its bundle identifier before the first public release. UserDefaults are keyed
/// by that identifier, so without this copy the existing settings, profiles and onboarding flags
/// would silently reset. Keys that already exist in the new domain are never overwritten.
enum LegacyDefaultsMigration {
    /// The bundle identifier used before the switch. This is the only place that still names it.
    static let legacyDomain = "com.paulp143.gesto"
    static let markerKey = "legacyDefaultsMigrated"

    /// Copies the legacy domain into `defaults` once. Returns the number of copied keys.
    @discardableResult
    static func run(defaults: UserDefaults = .standard, legacyDomain: String = legacyDomain) -> Int {
        guard !defaults.bool(forKey: markerKey) else { return 0 }
        defer { defaults.set(true, forKey: markerKey) }
        guard let legacy = defaults.persistentDomain(forName: legacyDomain) else { return 0 }
        var copied = 0
        for (key, value) in legacy where defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
            copied += 1
        }
        return copied
    }
}
