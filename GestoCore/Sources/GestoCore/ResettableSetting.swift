/// Settings of the "Allgemein" and "Darstellung" panes that can be reset one by one (issue #95; update check issue #133).
public enum ResettableSetting: CaseIterable, Hashable, Sendable {
    /// `GestoSettings.gesturesEnabled`.
    case gesturesEnabled
    /// `showsHelpBarOnActivation` and `helpBarDurationSeconds` as one group.
    case helpBar
    /// `GestoSettings.liquidGlassEnabled`.
    case liquidGlass
    /// `GestoSettings.checksForUpdates` (issue #133).
    case updateCheck
    /// `GestoSettings.collectsStatistics` (issue #214).
    case statistics
    /// `GestoSettings.hudPosition` (issue #177).
    case hudPosition
    /// `GestoSettings.helpBarPosition` (issue #177).
    case helpBarPosition
    /// `GestoSettings.trailStyle`, width and colour as one group (issue #177).
    case trail
    /// `GestoSettings.directionTolerance` (issue #177).
    case directionTolerance
    /// `GestoSettings.searchMenuEntries` (issue #229).
    case searchMenu
    /// `GestoSettings.gestureTrigger` (issue #260).
    case gestureTrigger
    /// `GestoSettings.trailEffects`: glow, arrow and arrow size as one group (issue #306).
    case trailEffects

    /// `true` if any field of this setting differs from `GestoSettings.default`.
    public func isModified(in settings: GestoSettings) -> Bool {
        let defaults = GestoSettings.default
        switch self {
        case .gesturesEnabled:
            return settings.gesturesEnabled != defaults.gesturesEnabled
        case .helpBar:
            return settings.showsHelpBarOnActivation != defaults.showsHelpBarOnActivation
                || settings.helpBarDurationSeconds != defaults.helpBarDurationSeconds
        case .liquidGlass:
            return settings.liquidGlassEnabled != defaults.liquidGlassEnabled
        case .updateCheck:
            return settings.checksForUpdates != defaults.checksForUpdates
        case .statistics:
            return settings.collectsStatistics != defaults.collectsStatistics
        case .hudPosition:
            return settings.hudPosition != defaults.hudPosition
        case .helpBarPosition:
            return settings.helpBarPosition != defaults.helpBarPosition
        case .trail:
            return settings.trailStyle != defaults.trailStyle
        case .directionTolerance:
            return settings.directionTolerance != defaults.directionTolerance
        case .searchMenu:
            return settings.searchMenuEntries != defaults.searchMenuEntries
        case .gestureTrigger:
            return settings.gestureTrigger != defaults.gestureTrigger
        case .trailEffects:
            return settings.trailEffects != defaults.trailEffects
        }
    }

    /// Sets exactly this setting's fields to `GestoSettings.default`; other fields stay. Idempotent.
    public func reset(in settings: inout GestoSettings) {
        let defaults = GestoSettings.default
        switch self {
        case .gesturesEnabled:
            settings.gesturesEnabled = defaults.gesturesEnabled
        case .helpBar:
            settings.showsHelpBarOnActivation = defaults.showsHelpBarOnActivation
            settings.setHelpBarDuration(seconds: defaults.helpBarDurationSeconds)
        case .liquidGlass:
            settings.liquidGlassEnabled = defaults.liquidGlassEnabled
        case .updateCheck:
            settings.checksForUpdates = defaults.checksForUpdates
        case .statistics:
            settings.collectsStatistics = defaults.collectsStatistics
        case .hudPosition:
            settings.hudPosition = defaults.hudPosition
        case .helpBarPosition:
            settings.helpBarPosition = defaults.helpBarPosition
        case .trail:
            settings.setTrailWidth(defaults.trailStyle.width)
            settings.setTrailColor(defaults.trailStyle.color)
        case .directionTolerance:
            settings.setDirectionTolerance(defaults.directionTolerance)
        case .searchMenu:
            settings.searchMenuEntries = defaults.searchMenuEntries
        case .gestureTrigger:
            settings.setGestureTrigger(defaults.gestureTrigger)
        case .trailEffects:
            settings.trailEffects = defaults.trailEffects
        }
    }
}
