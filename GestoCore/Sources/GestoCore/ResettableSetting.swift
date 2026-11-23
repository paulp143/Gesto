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
        }
    }
}
