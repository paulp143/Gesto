/// Platform-independent action triggered by a gesture.
///
/// The platform layer (e.g. GestoMac) maps each action to a concrete implementation such as a
/// keyboard shortcut. Raw values are the public action names of profiles, stable since 1.0
/// (dev-docs/public-interface.md).
public enum GestureAction: String, Sendable, Codable, CaseIterable {
    case back
    case forward
    case undo
    case redo
    /// Closes the active tab with ⌘W; apps without tabs close the window. Default ←→.
    case closeTab
    /// Reopens the last closed tab with ⇧⌘T (browsers, VS Code), the undo of `closeTab`. Default →←.
    case reopenTab
    /// ⌘W like `closeTab`. No default gesture since ←→ closes tabs and ↓→ opens the search menu; still
    /// bindable and decodable, so stored settings keep working.
    case closeWindow
    /// Hides the frontmost app with ⌘H (macOS "Hide <App>"). No default gesture since ↓→ opens the
    /// search menu (issue #229); still bindable.
    case hideApp
    case openSettings
    /// Opens the app menu at the pointer (issue #21). Handled by the input source, never by a performer.
    case openAppMenu
    /// Quits the frontmost app with ⌘Q (issue #77). With `GestoSettings.quitConfirmation` on,
    /// `GestureActionDispatcher` waits for the confirmation gesture first.
    case quitApp
    // Issue #78: extended default bindings.
    case newWindow
    case save
    case saveAs
    case newFolder
    case rename
    case selectAll
    case copy
    case paste
    case cut
    case italic
    case toggleSidebar
    case openHelp
    case spotlight
    case find
    case switchApp
    case screenshot
    case openGestoSettings
    /// Opens the search menu at the pointer when text is selected (issue #229). Handled by the input
    /// source, never by a performer. Default ↓→.
    case searchMenu
    /// Opens the function menu of the frontmost app at the pointer (issue #318). Handled by the input
    /// source, never by a performer. Default ↓→↓.
    case appFunctionMenu

    /// `true` for actions the input source opens itself: app menu, search menu, function menu.
    /// Internal on purpose: only the core dispatcher needs it; the public enum stays unchanged.
    var isHandledByInputSource: Bool {
        self == .openAppMenu || self == .searchMenu || self == .appFunctionMenu
    }
}
