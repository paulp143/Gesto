/// What was performed, as a stable storage key (issue #214). The file format is fixed from the
/// first release on, so every case has a fixed prefix and user shortcuts count by their id.
public enum UsageAction: Hashable, Sendable {
    case builtIn(GestureAction)
    /// A user shortcut from the settings, by its stable id.
    case userShortcut(id: String)
    /// A shortcut defined in an app profile, by its fixed title. Titles can be free text of the user, so only
    /// the first `maximumCustomTitleLength` characters are kept, when recording and when reading a file.
    case custom(title: String)
    case system(SystemFunction)
    case activateApp(bundleIdentifier: String)
    /// An app picked in the app ring. Not a gesture of its own: the ring opening was counted.
    case ringLaunch(bundleIdentifier: String)
    /// A key this version does not know (renamed or future action). Kept on rewrite.
    case unrecognized(String)

    /// Longest kept profile shortcut title, in characters.
    public static let maximumCustomTitleLength = 64

    private static func cappedTitle(_ title: String) -> String {
        String(title.prefix(maximumCustomTitleLength))
    }

    public init(_ action: BoundAction) {
        switch action {
        case .builtIn(let builtIn):
            self = .builtIn(builtIn)
        case .custom(let custom):
            if let id = custom.userShortcutID {
                self = .userShortcut(id: id)
            } else {
                self = .custom(title: Self.cappedTitle(custom.title))
            }
        case .system(let function):
            self = .system(function)
        case .activateApp(let app):
            self = .activateApp(bundleIdentifier: app.bundleIdentifier)
        }
    }

    /// "builtIn:undo", "userShortcut:<id>", "custom:Reload Window", "system:volumeUp",
    /// "activateApp:com.apple.finder", "ringLaunch:com.apple.Safari". `.unrecognized(s)` returns `s`.
    public var storageKey: String {
        switch self {
        case .builtIn(let action): "builtIn:\(action.rawValue)"
        case .userShortcut(let id): "userShortcut:\(id)"
        case .custom(let title): "custom:\(title)"
        case .system(let function): "system:\(function.rawValue)"
        case .activateApp(let bundleIdentifier): "activateApp:\(bundleIdentifier)"
        case .ringLaunch(let bundleIdentifier): "ringLaunch:\(bundleIdentifier)"
        case .unrecognized(let key): key
        }
    }

    /// Splits at the first ":". An unknown prefix, an unknown raw value or an empty value gives
    /// `.unrecognized(storageKey)`, so the key survives a rewrite unchanged.
    public init(storageKey: String) {
        guard let separator = storageKey.firstIndex(of: ":") else {
            self = .unrecognized(storageKey)
            return
        }
        let prefix = storageKey[..<separator]
        let value = String(storageKey[storageKey.index(after: separator)...])
        let parsed: UsageAction?
        switch prefix {
        case "builtIn": parsed = GestureAction(rawValue: value).map { .builtIn($0) }
        case "system": parsed = SystemFunction(rawValue: value).map { .system($0) }
        case _ where value.isEmpty: parsed = nil
        case "userShortcut": parsed = .userShortcut(id: value)
        case "custom": parsed = .custom(title: Self.cappedTitle(value))
        case "activateApp": parsed = .activateApp(bundleIdentifier: value)
        case "ringLaunch": parsed = .ringLaunch(bundleIdentifier: value)
        default: parsed = nil
        }
        self = parsed ?? .unrecognized(storageKey)
    }

    /// `false` only for `.ringLaunch`: a ring launch follows the ring opening, which was counted already.
    public var countsAsGesture: Bool {
        if case .ringLaunch = self { return false }
        return true
    }
}
