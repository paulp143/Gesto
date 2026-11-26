/// Pure rules for blocking gestures per app and per website (issues #106, #111). No Foundation:
/// the checks run on every secondary-button press.

/// Result of `GestoSettings.disableApp(_:reservedBundleIdentifiers:)`.
public enum AppDisableOutcome: Equatable, Sendable {
    case added
    case alreadyDisabled
    /// The app may not be blocked (Gesto itself); nothing changed.
    case reserved
    /// The app was listed but paused and is blocked again.
    case resumed
}

/// Result of `GestoSettings.disableCurrentSite(host:)`. Hosts are normalized.
public enum SiteDisableOutcome: Equatable, Sendable {
    case added(host: String)
    /// The host or one of its parent domains is already disabled; nothing changed.
    case alreadyCovered(host: String)
    /// No host, or one that does not normalize; nothing changed.
    case unreadable
    /// The domain was listed but paused and is disabled again.
    case resumed(host: String)
    /// The list is full (`GestoSettings.maximumBlockedSites`); nothing changed.
    case limitReached
}

/// What the event tap checks on a trigger press (issues #106, #111). Recomputed on app activation
/// and settings change only, never per event.
public struct GestureBlockState: Sendable, Equatable {
    /// `true` if the frontmost app is an active entry of `GestoSettings.blockedApps`.
    public var isFrontmostAppDisabled: Bool
    /// Disabled sites to check on a press. Empty unless the frontmost app shows websites, so other
    /// apps never trigger a site read.
    public var sitesToCheck: Set<String>
    /// Active link entries to check on a press. Empty unless the frontmost app shows websites; while
    /// empty, the press path is exactly the host-only one.
    public var linksToCheck: BlockedLinks

    /// Nothing blocked.
    public static let unblocked = GestureBlockState()

    public init(isFrontmostAppDisabled: Bool = false, sitesToCheck: Set<String> = [], linksToCheck: BlockedLinks = .none) {
        self.isFrontmostAppDisabled = isFrontmostAppDisabled
        self.sitesToCheck = sitesToCheck
        self.linksToCheck = linksToCheck
    }

    /// App rule first (no read), then the site rule via `ActiveSiteGate` (reads only if
    /// `sitesToCheck` or `linksToCheck` is non-empty; the path only if `linksToCheck` is non-empty).
    /// A `nil` source turns the site rule off. Fail-open for unknown sites.
    @MainActor
    public func allowsGesture(siteSource: (any ActiveSiteSource)?) -> Bool {
        if isFrontmostAppDisabled { return false }
        guard let siteSource else { return true }
        return ActiveSiteGate.gesturesAllowed(source: siteSource, disabledSites: sitesToCheck, disabledLinks: linksToCheck)
    }
}

extension GestoSettings {
    /// `true` if `bundleIdentifier` is an active (not paused) entry of `blockedApps`
    /// (case-insensitive). `false` for `nil`.
    public func isAppDisabled(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        let key = bundleIdentifier.lowercased()
        return blockedApps.contains { !$0.isPaused && $0.app.bundleIdentifier.lowercased() == key }
    }

    /// Appends `app` unless it is reserved or already listed (both case-insensitive). A listed but
    /// paused app is blocked again (`.resumed`); a reserved app is rejected even if it is listed.
    @discardableResult
    public mutating func disableApp(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> AppDisableOutcome {
        let key = app.bundleIdentifier.lowercased()
        if reservedBundleIdentifiers.contains(where: { $0.lowercased() == key }) { return .reserved }
        if let index = blockedApps.firstIndex(where: { $0.app.bundleIdentifier.lowercased() == key }) {
            if blockedApps[index].isPaused {
                blockedApps[index].isPaused = false
                return .resumed
            }
            return .alreadyDisabled
        }
        blockedApps.append(BlockedAppEntry(app: app))
        return .added
    }

    /// Removes the app with `bundleIdentifier` (case-insensitive), paused or not. `false` if it was
    /// not listed.
    @discardableResult
    public mutating func enableApp(bundleIdentifier: String) -> Bool {
        let key = bundleIdentifier.lowercased()
        guard let index = blockedApps.firstIndex(where: { $0.app.bundleIdentifier.lowercased() == key }) else {
            return false
        }
        blockedApps.remove(at: index)
        return true
    }

    /// Pauses or resumes the listed app with `bundleIdentifier` (case-insensitive). `false` if it is not
    /// listed. Idempotent.
    @discardableResult
    public mutating func setAppPaused(bundleIdentifier: String, _ paused: Bool) -> Bool {
        let key = bundleIdentifier.lowercased()
        guard let index = blockedApps.firstIndex(where: { $0.app.bundleIdentifier.lowercased() == key }) else {
            return false
        }
        blockedApps[index].isPaused = paused
        return true
    }

    /// Adds `site`. Rule order: an identical entry (active: `.alreadyCovered`; paused: made active,
    /// `.resumed`); an active domain entry covering `site.host` (`DisabledSites.contains`, so subdomains
    /// of a blocked domain are covered): `.alreadyCovered`; for a link, an active link on the same host
    /// whose path covers it: `.alreadyCovered`; otherwise inserted at its sorted position (`.added`).
    /// Paused entries cover nothing. Existing entries below the new one stay.
    @discardableResult
    public mutating func addSite(_ site: BlockedSite) -> SiteAddOutcome {
        if let index = blockedSites.firstIndex(where: { $0.site == site }) {
            if blockedSites[index].isPaused {
                blockedSites[index].isPaused = false
                return .resumed(site)
            }
            return .alreadyCovered(site)
        }
        if DisabledSites.contains(host: site.host, in: disabledSites) { return .alreadyCovered(site) }
        if let path = site.path, activeBlockedLinks.contains(host: site.host, path: path) {
            return .alreadyCovered(site)
        }
        guard blockedSites.count < Self.maximumBlockedSites else { return .limitReached(site) }
        insertBlockedSite(BlockedSiteEntry(site: site))
        return .added(site)
    }

    /// Pauses or resumes the listed `site`. `false` if it is not listed. Idempotent.
    @discardableResult
    public mutating func setSitePaused(_ site: BlockedSite, _ paused: Bool) -> Bool {
        guard let index = blockedSites.firstIndex(where: { $0.site == site }) else { return false }
        blockedSites[index].isPaused = paused
        return true
    }

    /// Removes the listed `site`, paused or not. `false` if it is not listed.
    @discardableResult
    public mutating func removeSite(_ site: BlockedSite) -> Bool {
        guard let index = blockedSites.firstIndex(where: { $0.site == site }) else { return false }
        blockedSites.remove(at: index)
        return true
    }

    /// Disables the site `host` read from the frontmost browser as a domain entry (see `addSite`).
    /// `.alreadyCovered` if the host or a parent domain is already disabled; `.resumed` if the domain
    /// was paused; `.unreadable` for `nil` or a host that does not normalize.
    @discardableResult
    public mutating func disableCurrentSite(host: String?) -> SiteDisableOutcome {
        guard let host, let site = BlockedSite(host: host) else { return .unreadable }
        switch addSite(site) {
        case .added: return .added(host: site.host)
        case .alreadyCovered: return .alreadyCovered(host: site.host)
        case .resumed: return .resumed(host: site.host)
        case .limitReached: return .limitReached
        }
    }

    /// Active (not paused) link entries, for the press check. Builds a new value: call it on app
    /// activation or settings change, never per event.
    public var activeBlockedLinks: BlockedLinks {
        BlockedLinks(blockedSites.lazy.filter { !$0.isPaused }.map(\.site))
    }

    /// Block state for the frontmost app. `sitesToCheck` is `disabledSites` and `linksToCheck` the
    /// `activeBlockedLinks` only if `frontmostShowsWebsites` (a supported browser), else empty.
    /// Paused entries are in neither.
    public func gestureBlockState(frontmostBundleIdentifier: String?, frontmostShowsWebsites: Bool) -> GestureBlockState {
        GestureBlockState(
            isFrontmostAppDisabled: isAppDisabled(bundleIdentifier: frontmostBundleIdentifier),
            sitesToCheck: frontmostShowsWebsites ? disabledSites : [],
            linksToCheck: frontmostShowsWebsites ? activeBlockedLinks : .none
        )
    }
}
