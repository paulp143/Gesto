/// A profile action that sends a freely defined shortcut (issue #11).
public struct CustomAction: Hashable, Sendable {
    /// Display title, non-empty and trimmed (the decoder guarantees this).
    public let title: String
    public let keys: KeyCombination
    /// Stable id of the user shortcut this action came from (issue #214), `nil` for profile shortcuts.
    /// Usage statistics count user shortcuts by this id, so renaming one does not split its counts.
    public let userShortcutID: String?

    public init(title: String, keys: KeyCombination, userShortcutID: String? = nil) {
        self.title = title
        self.keys = keys
        self.userShortcutID = userShortcutID
    }
}

/// What a gesture triggers: a built-in action, a profile-defined shortcut or a system function
/// the user bound to an own gesture in the settings (issue #25).
public enum BoundAction: Hashable, Sendable, CustomStringConvertible {
    case builtIn(GestureAction)
    case custom(CustomAction)
    case system(SystemFunction)
    case activateApp(LauncherApp)

    /// Log text: "undo", "custom(Reload Window)", "system(volumeUp)" or "activateApp(com.apple.finder)".
    /// Contains no coordinates.
    public var description: String {
        switch self {
        case .builtIn(let action): action.rawValue
        case .custom(let action): "custom(\(action.title))"
        case .system(let function): "system(\(function.rawValue))"
        case .activateApp(let app): "activateApp(\(app.bundleIdentifier))"
        }
    }
}
