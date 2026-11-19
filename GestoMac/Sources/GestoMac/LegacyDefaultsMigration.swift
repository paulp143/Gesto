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
    /// Set once the system Accessibility prompt was shown. Gesto only asks again while this is
    /// unset, and that prompt is what registers the app in the Accessibility list.
    static let accessibilityPromptShownKey = "accessibilityPromptShown"
    /// Keys that must not be copied. macOS ties the Accessibility grant to the bundle identifier,
    /// so the new app has none. Copying the "prompt shown" flag would suppress the prompt and the
    /// app would never appear in System Settings → Accessibility.
    static let excludedKeys: Set<String> = [accessibilityPromptShownKey, markerKey]

    /// Copies the legacy domain into `defaults` once. Returns the number of copied keys.
    ///
    /// The marker is set on every path, also when there is no legacy domain (a fresh install), so
    /// the lookup never repeats and an old plist that shows up later is not imported. Reading the
    /// legacy domain by name needs a non-sandboxed app; with App Sandbox this would find nothing.
    @discardableResult
    static func run(defaults: UserDefaults = .standard, legacyDomain: String = legacyDomain) -> Int {
        guard !defaults.bool(forKey: markerKey) else { return 0 }
        defer { defaults.set(true, forKey: markerKey) }
        guard let legacy = defaults.persistentDomain(forName: legacyDomain) else { return 0 }
        var copied = 0
        for (key, value) in legacy where !excludedKeys.contains(key) && defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
            copied += 1
        }
        return copied
    }
}
