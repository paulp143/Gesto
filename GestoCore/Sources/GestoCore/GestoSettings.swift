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

    /// Own gestures of the system functions (issue #25), recorded by the user in the settings.
    /// Default: empty, the functions are unbound. Stored as an object keyed by the function's raw
    /// value with the gesture as an array of direction raw values (the format of profile JSON,
    /// for example `{"volumeUp":["up","right"]}`). Unknown functions and invalid gestures
    /// (empty, repeated neighbors, longer than the recognizer allows) are dropped on decode.
    public var systemFunctionGestures: [SystemFunction: Gesture]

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
    /// an array of direction raw values and exactly one of "action", "system", "userShortcut" or
    /// "removed": true. Invalid entries are dropped on decode; for a repeated gesture the first wins.
    public var globalBindingOverrides: [Gesture: BindingOverride]

    /// Shortcuts the user defined (issue #75), referenced by id from `globalBindingOverrides`.
    /// Default: empty. Invalid entries and repeated ids (first wins) are dropped on decode.
    public var userShortcuts: [UserShortcut]

    public init(
        gesturesEnabled: Bool = true,
        disabledActions: Set<GestureAction> = [],
        launcherApps: MenuSlots<LauncherApp> = .empty,
        systemFunctionGestures: [SystemFunction: Gesture] = [:],
        helpBarDurationSeconds: Int = GestoSettings.defaultHelpBarDurationSeconds,
        showsHelpBarOnActivation: Bool = true,
        globalBindingOverrides: [Gesture: BindingOverride] = [:],
        userShortcuts: [UserShortcut] = []
    ) {
        self.gesturesEnabled = gesturesEnabled
        self.disabledActions = disabledActions
        self.launcherApps = launcherApps
        self.systemFunctionGestures = systemFunctionGestures.filter { !$0.value.isEmpty }
        self.helpBarDurationSeconds = Self.clampedHelpBarDuration(helpBarDurationSeconds)
        self.showsHelpBarOnActivation = showsHelpBarOnActivation
        self.globalBindingOverrides = globalBindingOverrides.filter { !$0.key.isEmpty }
        self.userShortcuts = Self.uniqueByID(userShortcuts)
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

    /// Binds `function` to `gesture`, or unbinds it for `nil` or an empty gesture.
    public mutating func setGesture(_ gesture: Gesture?, for function: SystemFunction) {
        if let gesture, !gesture.isEmpty {
            systemFunctionGestures[function] = gesture
        } else {
            systemFunctionGestures[function] = nil
        }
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

    private enum CodingKeys: String, CodingKey {
        case gesturesEnabled
        case disabledActions
        case launcherApps
        case systemFunctionGestures
        case helpBarDurationSeconds
        case showsHelpBarOnActivation
        case globalBindingOverrides
        case userShortcuts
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
        // A non-object or `null` takes the default; inside the object only invalid entries drop.
        if let entries = try? container.decodeIfPresent([String: LossyGesture].self, forKey: .systemFunctionGestures) {
            var gestures: [SystemFunction: Gesture] = [:]
            for (name, entry) in entries {
                if let function = SystemFunction(rawValue: name), let gesture = entry.gesture {
                    gestures[function] = gesture
                }
            }
            systemFunctionGestures = gestures
        } else {
            systemFunctionGestures = defaults.systemFunctionGestures
        }
        helpBarDurationSeconds = (try? container.decodeIfPresent(Int.self, forKey: .helpBarDurationSeconds))
            .flatMap { $0 }
            .map(Self.clampedHelpBarDuration)
            ?? defaults.helpBarDurationSeconds
        showsHelpBarOnActivation = (try? container.decodeIfPresent(Bool.self, forKey: .showsHelpBarOnActivation))
            ?? defaults.showsHelpBarOnActivation
        if let entries = try? container.decodeIfPresent([LossyBindingOverrideEntry].self, forKey: .globalBindingOverrides) {
            globalBindingOverrides = BindingOverrideCoding.decode(entries)
        } else {
            globalBindingOverrides = defaults.globalBindingOverrides
        }
        if let entries = try? container.decodeIfPresent([LossyUserShortcut].self, forKey: .userShortcuts) {
            userShortcuts = Self.uniqueByID(entries.compactMap(\.shortcut))
        } else {
            userShortcuts = defaults.userShortcuts
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(gesturesEnabled, forKey: .gesturesEnabled)
        // Sorted, because `Set` order is not deterministic.
        try container.encode(disabledActions.map(\.rawValue).sorted(), forKey: .disabledActions)
        try container.encode(helpBarDurationSeconds, forKey: .helpBarDurationSeconds)
        try container.encode(showsHelpBarOnActivation, forKey: .showsHelpBarOnActivation)
        var apps: [String: LauncherApp] = [:]
        for direction in MenuDirection.allCases {
            if let app = launcherApps[direction] { apps[direction.rawValue] = app }
        }
        try container.encode(apps, forKey: .launcherApps)
        var gestures: [String: [String]] = [:]
        for (function, gesture) in systemFunctionGestures where !gesture.isEmpty {
            gestures[function.rawValue] = gesture.directions.map(\.rawValue)
        }
        try container.encode(gestures, forKey: .systemFunctionGestures)
        try container.encode(BindingOverrideCoding.encodedEntries(globalBindingOverrides), forKey: .globalBindingOverrides)
        try container.encode(userShortcuts.map(EncodedUserShortcut.init), forKey: .userShortcuts)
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

/// One dictionary value that never fails to decode: anything that is not a valid `LauncherApp`
/// gives `nil` and is dropped by the caller.
private struct LossyLauncherApp: Decodable {
    let app: LauncherApp?

    init(from decoder: any Decoder) throws {
        app = try? LauncherApp(from: decoder)
    }
}


