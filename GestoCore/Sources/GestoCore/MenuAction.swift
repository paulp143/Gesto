/// What a menu entry triggers.
public enum MenuAction: Hashable, Sendable, CustomStringConvertible {
    /// Built-in action (never `.openAppMenu`, the decoder rejects it) or a custom shortcut.
    case bound(BoundAction)
    case system(SystemFunction)

    /// Log text: "undo", "custom(Copy)" or "system(volumeUp)". Contains no coordinates.
    public var description: String {
        switch self {
        case .bound(let action): action.description
        case .system(let function): "system(\(function.rawValue))"
        }
    }
}

/// One selectable menu entry.
public struct MenuEntry: Hashable, Sendable {
    public let action: MenuAction
    /// Trimmed, non-empty title from the file; `nil` for a named action without title
    /// (the platform layer then shows its own name for the action).
    public let title: String?

    public init(action: MenuAction, title: String?) {
        self.action = action
        self.title = title
    }
}

/// Platform seam: performs a selected menu action. Called synchronously from the input hook,
/// so implementations must return quickly (defer slow work).
@MainActor
public protocol MenuActionPerformer: AnyObject {
    func perform(_ action: MenuAction)
}
