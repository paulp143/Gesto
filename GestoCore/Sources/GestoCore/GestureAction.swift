/// Platform-independent action triggered by a gesture.
///
/// The platform layer (e.g. GestoMac) maps each action to a concrete implementation such as a
/// keyboard shortcut. Raw values are stable identifiers for future JSON profiles.
public enum GestureAction: String, Sendable, Codable, CaseIterable {
    case back
    case forward
    case undo
    case redo
    case closeWindow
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
    case openFinder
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
}
