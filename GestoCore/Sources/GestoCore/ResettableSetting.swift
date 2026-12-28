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
    /// The width in `GestoSettings.trailStyle` (issue #177).
    case trailWidth
    /// The colour in `GestoSettings.trailStyle`; the default follows the platform accent colour (issue #177).
    case trailColor
    /// `GestoSettings.directionTolerance` (issue #177).
    case directionTolerance
    /// `GestoSettings.searchMenuEntries` (issue #229).
    case searchMenu
    /// `GestoSettings.gestureTrigger` (issue #260).
    case gestureTrigger
    /// `GestoSettings.secondGestureTrigger` (issue #376).
    case secondGestureTrigger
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
        case .trailWidth:
            return settings.trailStyle.width != defaults.trailStyle.width
        case .trailColor:
            return settings.trailStyle.color != defaults.trailStyle.color
        case .directionTolerance:
            return settings.directionTolerance != defaults.directionTolerance
        case .searchMenu:
            return settings.searchMenuEntries != defaults.searchMenuEntries
        case .gestureTrigger:
            return settings.gestureTrigger != defaults.gestureTrigger
        case .secondGestureTrigger:
            return settings.secondGestureTrigger != defaults.secondGestureTrigger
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
        case .trailWidth:
            settings.setTrailWidth(defaults.trailStyle.width)
        case .trailColor:
            settings.setTrailColor(defaults.trailStyle.color)
        case .directionTolerance:
            settings.setDirectionTolerance(defaults.directionTolerance)
        case .searchMenu:
            settings.searchMenuEntries = defaults.searchMenuEntries
        case .gestureTrigger:
            settings.setGestureTrigger(defaults.gestureTrigger)
        case .secondGestureTrigger:
            settings.setSecondGestureTrigger(defaults.secondGestureTrigger)
        case .trailEffects:
            settings.trailEffects = defaults.trailEffects
        }
    }
}
