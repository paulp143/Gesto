/// Pure rules for blocking gestures per app and per website (issues #106, #111). No Foundation:
/// the checks run on every secondary-button press.

/// Result of `GestoSettings.disableApp(_:reservedBundleIdentifiers:)`.
public enum AppDisableOutcome: Equatable, Sendable {
    case added
    case alreadyDisabled
    /// The app may not be blocked (Gesto itself); nothing changed.
    case reserved
}

/// Result of `GestoSettings.disableCurrentSite(host:)`. Hosts are normalized.
public enum SiteDisableOutcome: Equatable, Sendable {
    case added(host: String)
    /// The host or one of its parent domains is already disabled; nothing changed.
    case alreadyCovered(host: String)
    /// No host, or one that does not normalize; nothing changed.
    case unreadable
}

/// What the event tap checks on a trigger press (issues #106, #111). Recomputed on app activation
/// and settings change only, never per event.
public struct GestureBlockState: Sendable, Equatable {
    /// `true` if the frontmost app is in `GestoSettings.disabledApps`.
    public var isFrontmostAppDisabled: Bool
    /// Disabled sites to check on a press. Empty unless the frontmost app shows websites, so other
    /// apps never trigger a site read.
    public var sitesToCheck: Set<String>

    /// Nothing blocked.
    public static let unblocked = GestureBlockState()

    public init(isFrontmostAppDisabled: Bool = false, sitesToCheck: Set<String> = []) {
        self.isFrontmostAppDisabled = isFrontmostAppDisabled
        self.sitesToCheck = sitesToCheck
    }

    /// App rule first (no read), then the site rule via `ActiveSiteGate` (reads only if
    /// `sitesToCheck` is non-empty). A `nil` source turns the site rule off. Fail-open for unknown sites.
    @MainActor
    public func allowsGesture(siteSource: (any ActiveSiteSource)?) -> Bool {
        if isFrontmostAppDisabled { return false }
        guard let siteSource else { return true }
        return ActiveSiteGate.gesturesAllowed(source: siteSource, disabledSites: sitesToCheck)
    }
}

extension GestoSettings {
    /// `true` if `bundleIdentifier` is in `disabledApps` (case-insensitive). `false` for `nil`.
    public func isAppDisabled(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        let key = bundleIdentifier.lowercased()
        return disabledApps.contains { $0.bundleIdentifier.lowercased() == key }
    }

    /// Appends `app` unless it is reserved or already present (both case-insensitive).
    @discardableResult
    public mutating func disableApp(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> AppDisableOutcome {
        let key = app.bundleIdentifier.lowercased()
        if reservedBundleIdentifiers.contains(where: { $0.lowercased() == key }) { return .reserved }
        if blockedApps.contains(where: { $0.app.bundleIdentifier.lowercased() == key }) { return .alreadyDisabled }
        blockedApps.append(BlockedAppEntry(app: app))
        return .added
    }

    /// Removes the app with `bundleIdentifier` (case-insensitive). `false` if it was not disabled.
    @discardableResult
    public mutating func enableApp(bundleIdentifier: String) -> Bool {
        let key = bundleIdentifier.lowercased()
        guard let index = blockedApps.firstIndex(where: { $0.app.bundleIdentifier.lowercased() == key }) else {
            return false
        }
        blockedApps.remove(at: index)
        return true
    }

    /// Disables the site `host` read from the frontmost browser. `.alreadyCovered` if the host or a
    /// parent domain is already disabled; `.unreadable` for `nil` or a host that does not normalize.
    @discardableResult
    public mutating func disableCurrentSite(host: String?) -> SiteDisableOutcome {
        guard let host, let normalized = DisabledSites.normalize(host: host) else { return .unreadable }
        if DisabledSites.contains(host: normalized, in: disabledSites) {
            return .alreadyCovered(host: normalized)
        }
        disableSite(normalized)
        return .added(host: normalized)
    }

    /// Block state for the frontmost app. `sitesToCheck` is `disabledSites` only if
    /// `frontmostShowsWebsites` (a supported browser), else empty.
    public func gestureBlockState(frontmostBundleIdentifier: String?, frontmostShowsWebsites: Bool) -> GestureBlockState {
        GestureBlockState(
            isFrontmostAppDisabled: isAppDisabled(bundleIdentifier: frontmostBundleIdentifier),
            sitesToCheck: frontmostShowsWebsites ? disabledSites : []
        )
    }
}
