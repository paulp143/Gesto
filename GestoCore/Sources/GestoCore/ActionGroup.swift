/// Coarse groups of performed actions, used for the Wrapped title (issue #221).
public enum ActionGroup: String, CaseIterable, Sendable {
    case navigation
    case tabs
    case closing
    case timeTravel
    case launcher
    case shortcuts
    case other

    /// Exhaustive on purpose: a new `GestureAction` must be placed in a group when it is added.
    public static func group(for action: GestureAction) -> ActionGroup {
        switch action {
        case .back, .forward:
            .navigation
        case .closeTab, .reopenTab, .newWindow:
            .tabs
        case .closeWindow, .hideApp, .quitApp:
            .closing
        case .undo, .redo:
            .timeTravel
        case .openAppMenu, .switchApp, .spotlight, .searchMenu, .appFunctionMenu:
            .launcher
        case .openSettings, .openGestoSettings, .save, .saveAs, .newFolder, .rename, .selectAll, .copy,
             .paste, .cut, .italic, .toggleSidebar, .openHelp, .find, .screenshot:
            .other
        }
    }

    public static func group(for action: UsageAction) -> ActionGroup {
        switch action {
        case .builtIn(let builtIn):
            group(for: builtIn)
        case .userShortcut, .custom:
            .shortcuts
        case .activateApp, .ringLaunch:
            .launcher
        case .system, .unrecognized:
            .other
        }
    }
}
