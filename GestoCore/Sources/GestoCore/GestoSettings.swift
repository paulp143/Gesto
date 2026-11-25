import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.

/// User preferences of Gesto as pure data. Persisted by `SettingsStore` through a platform
/// `SettingsStorage`.
///
/// Decoding is field-wise tolerant: a missing, `null` or mistyped field takes its documented
/// default, other fields keep their stored values and unknown keys are ignored. This keeps
/// stored values readable across versions that add or remove fields.
/// Fields are limited to types that always encode (Bool, Int, String, enums, structs made only
/// of such types, and arrays or string-keyed dictionaries of them), so encoding cannot fail;
/// floating-point fields would need a finite check.
public struct GestoSettings: Codable, Sendable, Equatable {
    /// Documented defaults, used for every missing or invalid field.
    public static let `default` = GestoSettings()

    /// `true`: gestures are recognized (the event hook is installed when permitted).
    /// `false`: paused; the hook is removed. Default: `true`.
    public var gesturesEnabled: Bool

    /// Actions the user switched off (issue #53). A disabled action triggers nothing, not even
    /// its shortcut. The disabled set is stored (not the enabled one) so that every action,
    /// including actions added by later versions, is on by default. Default: empty.
    /// Stored as a sorted array of raw values; unknown or invalid entries are dropped on decode.
    public var disabledActions: Set<GestureAction>

    /// Apps of the app menu, one per direction (gaps allowed). Default: empty, so the menu does
    /// not open. Stored as an object keyed by the direction's raw value; only occupied slots are
    /// written. Unknown directions and invalid entries are dropped on decode.
    public var launcherApps: MenuSlots<LauncherApp>

    /// Default seconds the help bar stays visible (issue #28).
    public static let defaultHelpBarDurationSeconds = 4
    /// Allowed seconds for the help bar duration. Values outside are clamped.
    public static let helpBarDurationRange: ClosedRange<Int> = 1...15

    /// Seconds the help bar at the bottom of the screen stays visible (issue #28). Default 4,
    /// clamped to `helpBarDurationRange`. Stored as an integer; a missing, `null` or non-integer
    /// value takes the default, an out-of-range value is clamped.
    public var helpBarDurationSeconds: Int

    /// `true`: the help bar appears whenever another app is activated (issue #29). `false`: it
    /// appears only on manual request. Default: `true`. A missing, `null` or non-boolean value
    /// takes the default.
    public var showsHelpBarOnActivation: Bool

    /// User changes of the global gestures relative to `ActionMap.globalDefaults` (issue #72).
    /// Default: empty. Stored as an array of entries sorted by hint order, each with the gesture as
    /// an array of direction raw values and exactly one of "action", "system", "userShortcut",
    /// "profileShortcut", "activateApp" or "removed": true. Invalid entries are dropped on decode; for a repeated gesture the first wins.
    public var globalBindingOverrides: [Gesture: BindingOverride]

    /// Shortcuts the user defined (issue #75), referenced by id from `globalBindingOverrides`.
    /// Default: empty. Invalid entries and repeated ids (first wins) are dropped on decode.
    public var userShortcuts: [UserShortcut]

    /// App profiles the user created in the settings (issue #73), in creation order. Default:
    /// empty. Stored as an array of objects with "bundleIdentifier", "name" and "bindingOverrides"
    /// (same entry format as `globalBindingOverrides`). Invalid entries are dropped on decode; for a
    /// repeated bundle identifier (case-insensitive) the first wins.
    public var appProfiles: [StoredAppProfile]

    /// Confirmation of "quit app" (issue #77). Default: on with ↑↓↑→. Stored as an object
    /// {"enabled": Bool, "gesture": [direction raw values]}; a missing, `null` or non-object value
    /// takes the default, inside the object each invalid field takes its default.
    public var quitConfirmation: QuitConfirmation

    /// Websites on which gestures are off (issue #108): the secondary-button drag passes through to the
    /// page. Normalized hosts only (`DisabledSites.normalize`); an entry also covers its subdomains.
    /// Never paths, queries or titles. Default: empty. Stored as a sorted array of strings; a missing,
    /// `null` or non-array value takes the default, invalid entries are dropped individually and
    /// entries that collapse after normalization are kept once. Change it through `disableSite(_:)`
    /// and `enableSite(_:)`.
    public internal(set) var disabledSites: Set<String>

    /// Apps in which gestures are off (issue #106): every secondary-button press passes through to the
    /// app. Default: empty. Stored as an array of {"bundleIdentifier","name"} in insertion order; a missing,
    /// `null` or non-array value takes the default, invalid entries are dropped individually, and for a
    /// repeated bundle identifier (case-insensitive) the first wins. Change it through
    /// `disableApp(_:reservedBundleIdentifiers:)` and `enableApp(bundleIdentifier:)`.
    public internal(set) var disabledApps: [LauncherApp]

    /// `true`: the help bar and the app menu use Liquid Glass where the system supports it (issues #38, #39).
    /// `false`: they keep the classic blurred background. Default: `true`. A missing, `null` or
    /// non-boolean value takes the default. Has no effect on systems without Liquid Glass.
    public var liquidGlassEnabled: Bool

    /// `true`: Gesto asks GitHub for the newest release at launch and on "Jetzt prüfen" (issue #133).
    /// This is the app's only network access. Default: `false`. A missing, `null` or non-boolean value
    /// takes the default.
    public var checksForUpdates: Bool

    public init(
        gesturesEnabled: Bool = true,
        disabledActions: Set<GestureAction> = [],
        launcherApps: MenuSlots<LauncherApp> = .empty,
        helpBarDurationSeconds: Int = GestoSettings.defaultHelpBarDurationSeconds,
        showsHelpBarOnActivation: Bool = true,
        globalBindingOverrides: [Gesture: BindingOverride] = [:],
        userShortcuts: [UserShortcut] = [],
        appProfiles: [StoredAppProfile] = [],
        quitConfirmation: QuitConfirmation = .default,
        disabledSites: Set<String> = [],
        disabledApps: [LauncherApp] = [],
        liquidGlassEnabled: Bool = true,
        checksForUpdates: Bool = false
    ) {
        self.gesturesEnabled = gesturesEnabled
        self.disabledActions = disabledActions
        self.launcherApps = launcherApps
        self.helpBarDurationSeconds = Self.clampedHelpBarDuration(helpBarDurationSeconds)
        self.showsHelpBarOnActivation = showsHelpBarOnActivation
        self.globalBindingOverrides = globalBindingOverrides.filter { !$0.key.isEmpty }
        self.userShortcuts = Self.uniqueByID(userShortcuts)
        self.appProfiles = Self.uniqueByBundleIdentifier(appProfiles)
        self.quitConfirmation = quitConfirmation
        self.disabledSites = Self.normalizedSites(disabledSites)
        self.disabledApps = Self.uniqueApps(disabledApps)
        self.liquidGlassEnabled = liquidGlassEnabled
        self.checksForUpdates = checksForUpdates
    }

    /// Normalizes every entry and drops the invalid ones.
    private static func normalizedSites(_ hosts: Set<String>) -> Set<String> {
        Set(hosts.compactMap { DisabledSites.normalize(host: $0) })
    }

    /// Keeps the first app per bundle identifier (case-insensitive).
    private static func uniqueApps(_ apps: [LauncherApp]) -> [LauncherApp] {
        var seen: Set<String> = []
        var unique: [LauncherApp] = []
        for app in apps where seen.insert(app.bundleIdentifier.lowercased()).inserted {
            unique.append(app)
        }
        return unique
    }

    /// Keeps the first profile per bundle identifier (case-insensitive).
    private static func uniqueByBundleIdentifier(_ profiles: [StoredAppProfile]) -> [StoredAppProfile] {
        var seen: Set<String> = []
        var unique: [StoredAppProfile] = []
        for profile in profiles {
            if seen.insert(profile.key).inserted {
                unique.append(profile)
            }
        }
        return unique
    }

    private static func uniqueByID(_ shortcuts: [UserShortcut]) -> [UserShortcut] {
        var seen: Set<String> = []
        var unique: [UserShortcut] = []
        for shortcut in shortcuts {
            if seen.insert(shortcut.id).inserted {
                unique.append(shortcut)
            }
        }
        return unique
    }

    /// Sets the help bar duration, clamped to `helpBarDurationRange`.
    public mutating func setHelpBarDuration(seconds: Int) {
        helpBarDurationSeconds = Self.clampedHelpBarDuration(seconds)
    }

    private static func clampedHelpBarDuration(_ seconds: Int) -> Int {
        min(max(seconds, helpBarDurationRange.lowerBound), helpBarDurationRange.upperBound)
    }

    /// Puts `app` into the slot of `direction`, or clears the slot for `nil`.
    public mutating func setLauncherApp(_ app: LauncherApp?, for direction: MenuDirection) {
        launcherApps[direction] = app
    }

    /// `true` unless the user switched `action` off.
    public func isActionEnabled(_ action: GestureAction) -> Bool {
        !disabledActions.contains(action)
    }

    /// Switches `action` on or off. Idempotent.
    public mutating func setAction(_ action: GestureAction, enabled: Bool) {
        if enabled {
            disabledActions.remove(action)
        } else {
            disabledActions.insert(action)
        }
    }

    /// Turns the secondary-button gesture off on the website `host` (issue #108). Returns the stored
    /// host, or `nil` (no change) if `host` does not normalize. Idempotent.
    @discardableResult
    public mutating func disableSite(_ host: String) -> String? {
        guard let normalized = DisabledSites.normalize(host: host) else { return nil }
        disabledSites.insert(normalized)
        return normalized
    }

    /// Removes the entry equal to the normalized form of `host`. Parent or child entries stay. Idempotent.
    public mutating func enableSite(_ host: String) {
        guard let normalized = DisabledSites.normalize(host: host) else { return }
        disabledSites.remove(normalized)
    }

    private enum CodingKeys: String, CodingKey {
        case gesturesEnabled
        case disabledActions
        case disabledSites
        case disabledApps
        case liquidGlassEnabled
        case checksForUpdates
        case launcherApps
        case systemFunctionGestures
        case helpBarDurationSeconds
        case showsHelpBarOnActivation
        case globalBindingOverrides
        case userShortcuts
        case appProfiles
        case quitConfirmation
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GestoSettings.default
        gesturesEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .gesturesEnabled))
            ?? defaults.gesturesEnabled
        // A non-array or `null` takes the default; inside the array only invalid entries drop.
        if let entries = try? container.decodeIfPresent([LossyAction].self, forKey: .disabledActions) {
            disabledActions = Set(entries.compactMap(\.action))
        } else {
            disabledActions = defaults.disabledActions
        }
        // A non-object or `null` takes the default; inside the object only invalid entries drop.
        if let entries = try? container.decodeIfPresent([String: LossyLauncherApp].self, forKey: .launcherApps) {
            var apps: [MenuDirection: LauncherApp] = [:]
            for (name, entry) in entries {
                if let direction = MenuDirection(rawValue: name), let app = entry.app {
                    apps[direction] = app
                }
            }
            launcherApps = MenuSlots(apps)
        } else {
            launcherApps = defaults.launcherApps
        }
        helpBarDurationSeconds = (try? container.decodeIfPresent(Int.self, forKey: .helpBarDurationSeconds))
            .flatMap { $0 }
            .map(Self.clampedHelpBarDuration)
            ?? defaults.helpBarDurationSeconds
        showsHelpBarOnActivation = (try? container.decodeIfPresent(Bool.self, forKey: .showsHelpBarOnActivation))
            ?? defaults.showsHelpBarOnActivation
        if let entries = try? container.decodeIfPresent([LossyBindingOverrideEntry].self, forKey: .globalBindingOverrides) {
            let decoded = BindingOverrideCoding.decode(entries)
            globalBindingOverrides = decoded.filter {
                if case .bound(.profileShortcut) = $0.value { return false }
                return true
            }
        } else {
            globalBindingOverrides = defaults.globalBindingOverrides
        }
        if let entries = try? container.decodeIfPresent([LossyUserShortcut].self, forKey: .userShortcuts) {
            userShortcuts = Self.uniqueByID(entries.compactMap(\.shortcut))
        } else {
            userShortcuts = defaults.userShortcuts
        }
        // A non-array or `null` takes the default; inside the array only unusable entries drop.
        if let entries = try? container.decodeIfPresent([LossyStoredAppProfile].self, forKey: .appProfiles) {
            appProfiles = Self.uniqueByBundleIdentifier(entries.compactMap(\.profile))
        } else {
            appProfiles = defaults.appProfiles
        }
        // A missing or `null` value takes the default; inside the object each invalid field takes its default.
        if let stored = try? container.decodeIfPresent(LossyQuitConfirmation.self, forKey: .quitConfirmation) {
            quitConfirmation = stored.value
        } else {
            quitConfirmation = defaults.quitConfirmation
        }

        // A non-array or `null` takes the default; inside the array only invalid entries drop.
        if let entries = try? container.decodeIfPresent([LossySiteHost].self, forKey: .disabledSites) {
            disabledSites = Set(entries.compactMap(\.host))
        } else {
            disabledSites = defaults.disabledSites
        }

        // A non-array or `null` takes the default; inside the array only invalid entries drop.
        if let entries = try? container.decodeIfPresent([LossyLauncherApp].self, forKey: .disabledApps) {
            disabledApps = Self.uniqueApps(entries.compactMap(\.app))
        } else {
            disabledApps = defaults.disabledApps
        }

        liquidGlassEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .liquidGlassEnabled))
            ?? defaults.liquidGlassEnabled
        checksForUpdates = (try? container.decodeIfPresent(Bool.self, forKey: .checksForUpdates))
            ?? defaults.checksForUpdates

        // Legacy field (issue #25), folded into `globalBindingOverrides` on decode and never written again (issue #72).
        if let entries = try? container.decodeIfPresent([String: LossyGesture].self, forKey: .systemFunctionGestures) {
            var legacy: [SystemFunction: Gesture] = [:]
            for (name, entry) in entries {
                if let function = SystemFunction(rawValue: name), let gesture = entry.gesture {
                    legacy[function] = gesture
                }
            }
            let folded = ActionBindings.global(defaults: .globalDefaults, systemFunctions: legacy)
            for (g, bound) in folded.actions {
                if case .system(let f) = bound,
                   globalBindingOverrides[g] == nil,
                   ActionMap.globalDefaults.systemBindings[g] != f {
                    globalBindingOverrides[g] = .bound(.system(f))
                }
            }
        }
        resolveQuitConfirmationCollision(defaults: .globalDefaults)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(gesturesEnabled, forKey: .gesturesEnabled)
        // Sorted, because `Set` order is not deterministic.
        try container.encode(disabledActions.map(\.rawValue).sorted(), forKey: .disabledActions)
        // Sorted, because `Set` order is not deterministic.
        try container.encode(disabledSites.sorted(), forKey: .disabledSites)
        // Stored order, because the user sees the list in the order it was added.
        try container.encode(disabledApps, forKey: .disabledApps)
        try container.encode(liquidGlassEnabled, forKey: .liquidGlassEnabled)
        try container.encode(checksForUpdates, forKey: .checksForUpdates)
        try container.encode(helpBarDurationSeconds, forKey: .helpBarDurationSeconds)
        try container.encode(showsHelpBarOnActivation, forKey: .showsHelpBarOnActivation)
        var apps: [String: LauncherApp] = [:]
        for direction in MenuDirection.allCases {
            if let app = launcherApps[direction] { apps[direction.rawValue] = app }
        }
        try container.encode(apps, forKey: .launcherApps)
        try container.encode(BindingOverrideCoding.encodedEntries(globalBindingOverrides), forKey: .globalBindingOverrides)
        try container.encode(userShortcuts.map(EncodedUserShortcut.init), forKey: .userShortcuts)
        try container.encode(appProfiles.map(EncodedStoredAppProfile.init), forKey: .appProfiles)
        try container.encode(EncodedQuitConfirmation(quitConfirmation), forKey: .quitConfirmation)
    }

    /// Decodes stored data. `nil`, invalid JSON or a non-object top level give `.default`. Never throws.
    public static func decoded(from data: Data?) -> GestoSettings {
        guard let data else { return .default }
        do {
            return try JSONDecoder().decode(GestoSettings.self, from: data)
        } catch {
            return .default
        }
    }

    /// Compact, key-sorted JSON.
    public func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

/// One array element that never fails to decode: non-strings and unknown action names (e.g.
/// actions removed in a later version) give `nil` and are dropped by the caller.
private struct LossyAction: Decodable {
    let action: GestureAction?

    init(from decoder: any Decoder) throws {
        let rawValue = try? decoder.singleValueContainer().decode(String.self)
        action = rawValue.flatMap(GestureAction.init(rawValue:))
    }
}

/// One array element that never fails to decode: non-strings and strings that do not normalize
/// give `nil` and are dropped by the caller.
private struct LossySiteHost: Decodable {
    let host: String?

    init(from decoder: any Decoder) throws {
        host = (try? decoder.singleValueContainer().decode(String.self)).flatMap(DisabledSites.normalize(host:))
    }
}

/// One dictionary value that never fails to decode: anything that is not a valid `LauncherApp`
/// gives `nil` and is dropped by the caller.
private struct LossyLauncherApp: Decodable {
    let app: LauncherApp?

    init(from decoder: any Decoder) throws {
        app = try? LauncherApp(from: decoder)
    }
}


