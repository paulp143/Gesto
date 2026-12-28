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
    /// page. Each entry is a domain (normalized host, also covers its subdomains) or a link the user typed
    /// in (exact host plus path, see `BlockedSite`), and can be paused: it then stays in the list but
    /// blocks nothing. Sorted by `BlockedSite`, unique by site (the first entry wins). Default: empty.
    /// Stored under the key "disabledSites" as a sorted array whose elements are a string (an active
    /// domain, the format of earlier versions) or an object {"host", "path"?, "paused"?} (a link or a
    /// paused entry). A missing, `null` or non-array value takes the default, invalid elements are
    /// dropped individually. Change it through `disableSite(_:)` and `enableSite(_:)`; never paths of
    /// visited pages are stored, only what the user entered.
    public internal(set) var blockedSites: [BlockedSiteEntry]

    /// Apps in which gestures are off (issue #106): every secondary-button press passes through to the
    /// app. An entry can be paused: it then stays in the list but blocks nothing. Default: empty. Stored
    /// under the key "disabledApps" as an array of {"bundleIdentifier","name","paused"?} in insertion
    /// order ("paused" only when `true`); a missing, `null` or non-array value takes the default, invalid
    /// entries are dropped individually, and for a repeated bundle identifier (case-insensitive) the
    /// first wins. Change it through `disableApp(_:reservedBundleIdentifiers:)` and
    /// `enableApp(bundleIdentifier:)`.
    public internal(set) var blockedApps: [BlockedAppEntry]

    /// Hosts of the active domain entries of `blockedSites`. Paused entries and links are not included.
    /// Never call it per event: it builds a new set; the event path uses the precomputed block state.
    public var disabledSites: Set<String> {
        Set(blockedSites.lazy.filter { !$0.isPaused && !$0.site.isLink }.map(\.site.host))
    }

    /// Active apps of `blockedApps` in insertion order. Paused apps are not included.
    public var disabledApps: [LauncherApp] {
        blockedApps.filter { !$0.isPaused }.map(\.app)
    }

    /// `true`: the help bar and the app menu use Liquid Glass where the system supports it (issues #38, #39).
    /// `false`: they keep the classic blurred background. Default: `true`. A missing, `null` or
    /// non-boolean value takes the default. Has no effect on systems without Liquid Glass.
    public var liquidGlassEnabled: Bool

    /// `true`: Gesto asks GitHub for the newest release at launch and on "Jetzt prüfen" (issue #133).
    /// This is the app's only network access. Default: `false`. A missing, `null` or non-boolean value
    /// takes the default.
    public var checksForUpdates: Bool

    /// `true`: Gesto counts performed gestures per day on this Mac for the yearly Gesto Wrapped (issue #214).
    /// Nothing leaves the Mac. Default: `true`. A missing, `null` or non-boolean value takes the default.
    public var collectsStatistics: Bool

    /// Where the HUD appears (issue #177). Default: bottom center. Stored under "hudPosition" as
    /// {"mode":"pointer"} or {"mode":"screen","x":0...1000,"y":0...1000} (per mille of the visible
    /// frame). Invalid data takes the default; see `LossyOverlayPosition`.
    public var hudPosition: OverlayPosition

    /// Where the help bar appears (issue #177). Same format and default as `hudPosition`, stored under
    /// "helpBarPosition".
    public var helpBarPosition: OverlayPosition

    /// Width and colour of the trail line (issue #177). Default: 4 and the accent colour. Stored under
    /// "trailStyle" as {"width":1...12,"color":"accent" | "#RRGGBB"}; each invalid field takes its default.
    /// Change it through `setTrailWidth(_:)` and `setTrailColor(_:)`.
    public private(set) var trailStyle: TrailStyle

    /// Glow, arrow and arrow size of the macOS trail (issues #303, #304, #306). Default: `TrailEffects.default`.
    /// Stored under "trailEffects", written only when it differs from the default; see `TrailEffects`.
    public var trailEffects: TrailEffects

    /// Minimum stroke segment in points (macOS) or pixels (Linux), clamped to `DirectionTolerance.range`
    /// (issue #177). Default: 20. Stored under "directionTolerance" as an integer; a missing, `null` or
    /// non-integer value takes the default, an out-of-range value is clamped. Change it through
    /// `setDirectionTolerance(_:)`.
    public private(set) var directionTolerance: Int

    /// Button, key or modifiers that start gesture mode (issues #260, #279). Default `.secondaryButtonDrag`.
    /// Stored under "gestureTrigger": a preset as its identifier string, any other trigger as an object (see
    /// `GestureTriggerCoding.swift`). Written only when it differs from the default. A missing, `null`, or
    /// invalid value takes the default. Older versions read an object as the default. Change it through
    /// `setGestureTrigger(_:)`.
    public var gestureTrigger: GestureTrigger { gestureTriggers.first }

    /// Optional second trigger, active at the same time (issue #376). Default `nil` (off). Stored under
    /// "secondGestureTrigger" in the same forms as `gestureTrigger`, only when set. A missing, `null` or invalid
    /// value, or the same input as `gestureTrigger`, means off. Only macOS uses it; Linux keeps it when saving.
    public var secondGestureTrigger: GestureTrigger? { gestureTriggers.second }

    /// Both triggers. Change them through `setGestureTrigger(_:)` and `setSecondGestureTrigger(_:)`.
    public private(set) var gestureTriggers: GestureTriggers

    /// Entries of the search menu (issue #229), always normalized (see `SearchMenuEntry.normalized`).
    /// Default: `SearchMenuEntry.defaults`. Stored under "searchMenuEntries" only when the list differs
    /// from the defaults, so users who never changed it get future defaults. Decoding is lossy: a missing,
    /// `null` or non-array value takes the defaults, a broken element is skipped.
    public internal(set) var searchMenuEntries: [SearchMenuEntry]

    /// UI language chosen in the General tab (issue #262). Default `.system`. Stored under "language" as
    /// "system", "de" or "en", and only when it differs from the default, so unchanged settings stay as they
    /// were; a missing, `null` or unknown value takes the default. Read at process start only.
    public var languagePreference: LanguagePreference

    /// `true`: gestures are off on the websites of `blockedSites` under Linux (issue #336). Default: `false`.
    /// Stored under "linuxSiteBlockingEnabled" only when `true`; a missing, `null` or non-boolean value takes
    /// the default. Only Linux uses it. Whether Gesto switched the accessibility services on for it is not
    /// stored here, because that describes the machine and not a preference.
    public var linuxSiteBlockingEnabled: Bool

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
        checksForUpdates: Bool = false,
        collectsStatistics: Bool = true,
        blockedSites: [BlockedSiteEntry] = [],
        blockedApps: [BlockedAppEntry] = [],
        hudPosition: OverlayPosition = .bottomCenter,
        helpBarPosition: OverlayPosition = .bottomCenter,
        trailStyle: TrailStyle = .default,
        trailEffects: TrailEffects = .default,
        directionTolerance: Int = DirectionTolerance.defaultPoints,
        gestureTrigger: GestureTrigger = .secondaryButtonDrag,
        secondGestureTrigger: GestureTrigger? = nil,
        searchMenuEntries: [SearchMenuEntry] = SearchMenuEntry.defaults,
        languagePreference: LanguagePreference = .system,
        linuxSiteBlockingEnabled: Bool = false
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
        // `blockedSites` / `blockedApps` come first, so a paused entry wins over the same plain one.
        self.blockedSites = Self.uniqueSortedSites(
            blockedSites + disabledSites.compactMap { BlockedSite(host: $0).map { BlockedSiteEntry(site: $0) } }
        )
        self.blockedApps = Self.uniqueAppEntries(blockedApps + disabledApps.map { BlockedAppEntry(app: $0) })
        self.liquidGlassEnabled = liquidGlassEnabled
        self.checksForUpdates = checksForUpdates
        self.collectsStatistics = collectsStatistics
        self.hudPosition = hudPosition
        self.helpBarPosition = helpBarPosition
        self.trailStyle = trailStyle
        self.trailEffects = trailEffects
        self.directionTolerance = DirectionTolerance.clamped(directionTolerance)
        self.gestureTriggers = GestureTriggers(gestureTrigger, second: secondGestureTrigger)
        self.searchMenuEntries = SearchMenuEntry.normalized(searchMenuEntries)
        self.languagePreference = languagePreference
        self.linuxSiteBlockingEnabled = linuxSiteBlockingEnabled
    }

    /// Most website entries a settings file can hold. Further entries are dropped on load and refused
    /// by `addSite`, so a damaged or hand-edited file cannot make the list unbounded.
    public static let maximumBlockedSites = 1000

    /// Keeps the first entry per site (at most `maximumBlockedSites`) and sorts by `BlockedSite`.
    private static func uniqueSortedSites(_ entries: [BlockedSiteEntry]) -> [BlockedSiteEntry] {
        var seen: Set<BlockedSite> = []
        var unique: [BlockedSiteEntry] = []
        for entry in entries where seen.insert(entry.site).inserted {
            unique.append(entry)
            if unique.count == maximumBlockedSites { break }
        }
        return unique.sorted { $0.site < $1.site }
    }

    /// Keeps the first entry per bundle identifier (case-insensitive).
    private static func uniqueAppEntries(_ entries: [BlockedAppEntry]) -> [BlockedAppEntry] {
        var seen: Set<String> = []
        var unique: [BlockedAppEntry] = []
        for entry in entries where seen.insert(entry.app.bundleIdentifier.lowercased()).inserted {
            unique.append(entry)
        }
        return unique
    }

    /// Inserts `entry` at its sorted position. The caller made sure its site is not listed yet.
    mutating func insertBlockedSite(_ entry: BlockedSiteEntry) {
        let index = blockedSites.firstIndex { entry.site < $0.site } ?? blockedSites.endIndex
        blockedSites.insert(entry, at: index)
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

    /// Sets the minimum stroke segment, clamped to `DirectionTolerance.range` (issue #177).
    public mutating func setDirectionTolerance(_ points: Int) {
        directionTolerance = DirectionTolerance.clamped(points)
    }

    /// Sets the input that starts gesture mode (issue #260). Turns the second trigger off if both would be equal.
    public mutating func setGestureTrigger(_ trigger: GestureTrigger) {
        gestureTriggers = GestureTriggers(trigger, second: gestureTriggers.second)
    }

    /// Sets the second trigger; `nil` or the same input as the first turns it off (issue #376).
    public mutating func setSecondGestureTrigger(_ trigger: GestureTrigger?) {
        gestureTriggers = GestureTriggers(gestureTriggers.first, second: trigger)
    }

    /// Sets the trail line width, clamped to `TrailStyle.widthRange` (issue #177).
    public mutating func setTrailWidth(_ width: Int) {
        trailStyle = TrailStyle(width: width, color: trailStyle.color)
    }

    /// Sets the trail line colour (issue #177).
    public mutating func setTrailColor(_ color: TrailColor) {
        trailStyle = TrailStyle(width: trailStyle.width, color: color)
    }

    /// Recognizer parameters for `directionTolerance` in points (issue #177). Builds a new value and
    /// precomputes its angle table: call it when settings change, never per pointer event.
    public var recognizerConfiguration: RecognizerConfiguration {
        RecognizerConfiguration(minimumSegmentLength: Double(directionTolerance))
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

    /// Turns the secondary-button gesture off on the website `host` (issue #108): inserts the exact
    /// domain entry, or makes it active again if it was paused. Returns the stored host, or `nil` (no
    /// change) if `host` does not normalize. Idempotent.
    @discardableResult
    public mutating func disableSite(_ host: String) -> String? {
        guard let site = BlockedSite(host: host) else { return nil }
        if let index = blockedSites.firstIndex(where: { $0.site == site }) {
            blockedSites[index].isPaused = false
        } else {
            insertBlockedSite(BlockedSiteEntry(site: site))
        }
        return site.host
    }

    /// Removes the domain entry equal to the normalized form of `host` (paused or not). Parent or
    /// child entries and links on the host stay. Idempotent.
    public mutating func enableSite(_ host: String) {
        guard let site = BlockedSite(host: host) else { return }
        blockedSites.removeAll { $0.site == site }
    }

    private enum CodingKeys: String, CodingKey {
        case gesturesEnabled
        case disabledActions
        case disabledSites
        case disabledApps
        case liquidGlassEnabled
        case checksForUpdates
        case collectsStatistics
        /// Marker written by every save: the one-time carry-over of the "close window" switch to
        /// "close tab" has happened. Absent in data written before ←→ closed tabs.
        case closeTabSwitchMigrated
        case launcherApps
        case systemFunctionGestures
        case helpBarDurationSeconds
        case showsHelpBarOnActivation
        case globalBindingOverrides
        case userShortcuts
        case appProfiles
        case quitConfirmation
        case hudPosition
        case helpBarPosition
        case trailStyle
        case trailEffects
        case directionTolerance
        case gestureTrigger
        case secondGestureTrigger
        case searchMenuEntries
        case languagePreference = "language"
        case linuxSiteBlockingEnabled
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
        // One-time carry-over: before ←→ closed tabs, "Fenster schließen" was the only ⌘W gesture
        // switch. Whoever switched it off meant "no ⌘W by gesture", so "Tab schließen" starts off too.
        // The marker makes this run once; afterwards the two switches are independent.
        let closeTabSwitchMigrated = ((try? container.decodeIfPresent(Bool.self, forKey: .closeTabSwitchMigrated)) ?? nil) == true
        if !closeTabSwitchMigrated, disabledActions.contains(.closeWindow) {
            disabledActions.insert(.closeTab)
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
        if let entries = try? container.decodeIfPresent([LossyBlockedSite].self, forKey: .disabledSites) {
            blockedSites = Self.uniqueSortedSites(entries.compactMap(\.entry))
        } else {
            blockedSites = defaults.blockedSites
        }

        // A non-array or `null` takes the default; inside the array only invalid entries drop.
        if let entries = try? container.decodeIfPresent([LossyBlockedApp].self, forKey: .disabledApps) {
            blockedApps = Self.uniqueAppEntries(entries.compactMap(\.entry))
        } else {
            blockedApps = defaults.blockedApps
        }

        liquidGlassEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .liquidGlassEnabled))
            ?? defaults.liquidGlassEnabled
        checksForUpdates = (try? container.decodeIfPresent(Bool.self, forKey: .checksForUpdates))
            ?? defaults.checksForUpdates
        collectsStatistics = (try? container.decodeIfPresent(Bool.self, forKey: .collectsStatistics))
            ?? defaults.collectsStatistics

        // Issue #177. The lossy types never throw; a `null` or missing value takes the default.
        hudPosition = ((try? container.decodeIfPresent(LossyOverlayPosition.self, forKey: .hudPosition)) ?? nil)?.value
            ?? defaults.hudPosition
        helpBarPosition = ((try? container.decodeIfPresent(LossyOverlayPosition.self, forKey: .helpBarPosition)) ?? nil)?.value
            ?? defaults.helpBarPosition
        trailStyle = ((try? container.decodeIfPresent(LossyTrailStyle.self, forKey: .trailStyle)) ?? nil)?.value
            ?? defaults.trailStyle
        // Issue #306. Lossy like the trail style; a `null` or missing value takes the default.
        trailEffects = ((try? container.decodeIfPresent(LossyTrailEffects.self, forKey: .trailEffects)) ?? nil)?.value
            ?? defaults.trailEffects
        // Issue #229. Lossy: a `null`, missing or non-array value takes the defaults; broken elements are skipped.
        if let entries = try? container.decodeIfPresent([LossySearchMenuEntry].self, forKey: .searchMenuEntries) {
            searchMenuEntries = SearchMenuEntry.normalized(entries.compactMap(\.entry))
        } else {
            searchMenuEntries = defaults.searchMenuEntries
        }
        // Issue #262. Lossy: a missing, `null`, mistyped or unknown value takes the default.
        languagePreference = ((try? container.decodeIfPresent(String.self, forKey: .languagePreference)) ?? nil)
            .flatMap(LanguagePreference.init(rawValue:))
            ?? defaults.languagePreference
        // Issue #336. Lossy: a missing, `null` or non-boolean value takes the default.
        linuxSiteBlockingEnabled = ((try? container.decodeIfPresent(Bool.self, forKey: .linuxSiteBlockingEnabled)) ?? nil)
            ?? defaults.linuxSiteBlockingEnabled
        directionTolerance = ((try? container.decodeIfPresent(Int.self, forKey: .directionTolerance)) ?? nil)
            .map(DirectionTolerance.clamped)
            ?? defaults.directionTolerance
        // Issue #260. Lossy: a missing, `null`, non-string or unknown value takes the default.
        let firstTrigger = ((try? container.decodeIfPresent(LossyGestureTrigger.self, forKey: .gestureTrigger)) ?? nil)?
            .value
            ?? defaults.gestureTrigger
        // Issue #376. Lossy: anything but a valid trigger that differs from the first means off.
        let secondTrigger = ((try? container.decodeIfPresent(LossyGestureTrigger.self, forKey: .secondGestureTrigger)) ?? nil)?
            .value
        gestureTriggers = GestureTriggers(firstTrigger, second: secondTrigger)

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
        // Sorted by `BlockedSite`. An active domain is a plain string, exactly as earlier versions wrote
        // it; links and paused entries are objects.
        var sites = container.nestedUnkeyedContainer(forKey: .disabledSites)
        for entry in blockedSites {
            if entry.site.isLink || entry.isPaused {
                try sites.encode(EncodedBlockedSite(entry))
            } else {
                try sites.encode(entry.site.host)
            }
        }
        // Stored order, because the user sees the list in the order it was added.
        try container.encode(blockedApps.map(EncodedBlockedApp.init), forKey: .disabledApps)
        try container.encode(liquidGlassEnabled, forKey: .liquidGlassEnabled)
        try container.encode(checksForUpdates, forKey: .checksForUpdates)
        try container.encode(collectsStatistics, forKey: .collectsStatistics)
        try container.encode(EncodedOverlayPosition(hudPosition), forKey: .hudPosition)
        try container.encode(EncodedOverlayPosition(helpBarPosition), forKey: .helpBarPosition)
        try container.encode(EncodedTrailStyle(trailStyle), forKey: .trailStyle)
        // Written only when changed (issue #306); inside, only the changed fields.
        if trailEffects != .default {
            try container.encode(EncodedTrailEffects(trailEffects), forKey: .trailEffects)
        }
        try container.encode(directionTolerance, forKey: .directionTolerance)
        // Written only when changed (issue #260), so unchanged settings keep the defaults of future versions.
        if gestureTrigger != .secondaryButtonDrag {
            try container.encode(EncodedGestureTrigger(gestureTrigger), forKey: .gestureTrigger)
        }
        // Written only when set (issue #376).
        if let secondGestureTrigger {
            try container.encode(EncodedGestureTrigger(secondGestureTrigger), forKey: .secondGestureTrigger)
        }
        // Written only when changed, so unchanged settings keep the defaults of future versions.
        try container.encodeIfPresent(
            searchMenuEntries == SearchMenuEntry.defaults ? nil : searchMenuEntries.map(EncodedSearchMenuEntry.init),
            forKey: .searchMenuEntries
        )
        // Written only when changed (issue #262), like the trigger.
        if languagePreference != .system {
            try container.encode(languagePreference.rawValue, forKey: .languagePreference)
        }
        // Written only when on (issue #336), so settings without it stay as they were.
        if linuxSiteBlockingEnabled {
            try container.encode(true, forKey: .linuxSiteBlockingEnabled)
        }
        // Always true: whatever is saved has passed the one-time close tab carry-over (see `init(from:)`).
        try container.encode(true, forKey: .closeTabSwitchMigrated)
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

/// One array element that never fails to decode: a string is an active domain, an object
/// {"host", "path"?, "paused"?} a link or paused entry. Anything else (non-string and non-object
/// elements, a missing or invalid host, a non-string path, a path that is too long) gives `nil` and is
/// dropped by the caller. A `null` or non-boolean "paused" counts as `false`, a `null` path as a domain.
private struct LossyBlockedSite: Decodable {
    let entry: BlockedSiteEntry?

    private enum CodingKeys: String, CodingKey {
        case host
        case path
        case paused
    }

    init(from decoder: any Decoder) throws {
        if let host = try? decoder.singleValueContainer().decode(String.self) {
            entry = BlockedSite(host: host).map { BlockedSiteEntry(site: $0) }
            return
        }
        guard let container = try? decoder.container(keyedBy: CodingKeys.self),
              let host = try? container.decode(String.self, forKey: .host) else {
            entry = nil
            return
        }
        var path: String?
        if container.contains(.path), (try? container.decodeNil(forKey: .path)) != true {
            guard let value = try? container.decode(String.self, forKey: .path) else {
                entry = nil
                return
            }
            path = value
        }
        let paused = (try? container.decodeIfPresent(Bool.self, forKey: .paused)) ?? false
        entry = BlockedSite(host: host, path: path).map { BlockedSiteEntry(site: $0, isPaused: paused) }
    }
}

/// Encoded form of a link or paused website entry. `path` and `paused` are written only when set.
private struct EncodedBlockedSite: Encodable {
    let entry: BlockedSiteEntry

    init(_ entry: BlockedSiteEntry) {
        self.entry = entry
    }

    private enum CodingKeys: String, CodingKey {
        case host
        case path
        case paused
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entry.site.host, forKey: .host)
        try container.encodeIfPresent(entry.site.path, forKey: .path)
        try container.encodeIfPresent(entry.isPaused ? true : nil, forKey: .paused)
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

/// One `disabledApps` element that never fails to decode: anything that is not a valid `LauncherApp`
/// gives `nil` and is dropped by the caller. A missing, `null` or non-boolean "paused" counts as `false`.
private struct LossyBlockedApp: Decodable {
    let entry: BlockedAppEntry?

    private enum CodingKeys: String, CodingKey {
        case paused
    }

    init(from decoder: any Decoder) throws {
        guard let app = try? LauncherApp(from: decoder) else {
            entry = nil
            return
        }
        let paused = (try? decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(Bool.self, forKey: .paused)) ?? false
        entry = BlockedAppEntry(app: app, isPaused: paused)
    }
}

/// Encoded form of an app entry: the `LauncherApp` fields, plus "paused" only when `true`.
private struct EncodedBlockedApp: Encodable {
    let entry: BlockedAppEntry

    init(_ entry: BlockedAppEntry) {
        self.entry = entry
    }

    private enum CodingKeys: String, CodingKey {
        case bundleIdentifier
        case name
        case paused
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entry.app.bundleIdentifier, forKey: .bundleIdentifier)
        try container.encode(entry.app.name, forKey: .name)
        try container.encodeIfPresent(entry.isPaused ? true : nil, forKey: .paused)
    }
}


