/// A decoded app profile: the bundle identifier and its own valid bindings (not yet overlaid).
public struct ActionProfile: Sendable, Equatable {
    /// As written in the file, trimmed.
    public let bundleIdentifier: String
    /// File name, for logs.
    public let source: String
    /// Valid entries only.
    public let bindings: ActionBindings

    public init(bundleIdentifier: String, source: String, bindings: ActionBindings) {
        self.bundleIdentifier = bundleIdentifier
        self.source = source
        self.bindings = bindings
    }
}
