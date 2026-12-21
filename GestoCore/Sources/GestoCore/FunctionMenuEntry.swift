/// One row of an app's function menu (issue #318): title, optional SF Symbol name, shortcut.
public struct FunctionMenuEntry: Hashable, Sendable {
    /// Upper bound for one menu; more entries are ignored with an error (issue #319).
    public static let maximumCount = 20
    /// Longest title in characters; a longer title is cut (issue #322, security review).
    public static let maximumTitleLength = 100
    /// Longest icon name in characters.
    static let maximumIconLength = 64

    /// Trimmed, never empty.
    public let title: String
    /// SF Symbol name, trimmed; `nil` if absent or empty.
    public let icon: String?
    public let keys: KeyCombination

    public init(title: String, icon: String?, keys: KeyCombination) {
        self.title = title
        self.icon = icon
        self.keys = keys
    }

    /// The shortcut as a custom action; what the performer sends.
    public var action: CustomAction { CustomAction(title: title, keys: keys) }
}
