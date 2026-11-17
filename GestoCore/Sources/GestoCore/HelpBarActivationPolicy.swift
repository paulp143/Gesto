/// What an app activation does with the help bar (issue #29).
public enum HelpBarActivationDecision: Sendable, Equatable {
    /// Show the help bar for the activated app. A visible bar gets the new content and a fresh timer.
    case show
    /// Hide a visible bar: Gesto itself became active, so the bar would describe the previous app.
    case hide
    /// Leave the bar alone: automatic showing is off or gestures are not running.
    case ignore
}

/// Pure rule for the automatic help bar (issue #29). O(1), no allocation; called once per app
/// activation, before any bindings are computed.
public enum HelpBarActivationPolicy {
    /// `.ignore` if `showsOnActivation` is off or `status` is not `.running`; otherwise `.hide` if
    /// `bundleIdentifier` matches `ownBundleIdentifier` case-insensitively (both non-nil, matching
    /// `ProfileCatalog`); otherwise `.show` (also for a `nil` identifier: the globals apply there).
    public static func decision(
        forActivatedBundleIdentifier bundleIdentifier: String?,
        ownBundleIdentifier: String?,
        showsOnActivation: Bool,
        status: GestureInputStatus
    ) -> HelpBarActivationDecision {
        guard showsOnActivation, status == .running else { return .ignore }
        if let bundleIdentifier, let ownBundleIdentifier,
           bundleIdentifier.caseInsensitiveCompare(ownBundleIdentifier) == .orderedSame {
            return .hide
        }
        return .show
    }
}
