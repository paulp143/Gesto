/// A decoded app profile: the bundle identifier and its own valid bindings (not yet overlaid).
public struct ActionProfile: Sendable, Equatable {
    /// As written in the file, trimmed.
    public let bundleIdentifier: String
    /// File name, for logs.
    public let source: String
    /// Valid entries only.
    public let bindings: ActionBindings
    /// Gestures the profile occupies without an action (for example a user shortcut that no longer
    /// exists). They block the global binding of the same gesture in this app, so the gesture does
    /// nothing there instead of falling back to the global action.
    public let unbound: Set<Gesture>
    /// Inactive template bindings of a bundled profile (issue #79): decoded from entries with
    /// `"enabled": false`. Never overlaid at runtime; `BundledProfileBase` exposes them.
    public let templates: ActionBindings
    /// Function menu of the profile (issue #318). `nil`: no valid `menu` section; the menu then falls back to
    /// the custom shortcuts in `bindings` (issue #324). `[]`: the profile switches the menu off.
    public let menu: [FunctionMenuEntry]?

    public init(
        bundleIdentifier: String,
        source: String,
        bindings: ActionBindings,
        unbound: Set<Gesture> = [],
        templates: ActionBindings = ActionBindings(),
        menu: [FunctionMenuEntry]? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.source = source
        self.bindings = bindings
        self.unbound = unbound
        self.templates = templates
        self.menu = menu
    }
}
