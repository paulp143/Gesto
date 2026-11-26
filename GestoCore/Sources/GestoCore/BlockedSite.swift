/// A website entry of the "Gesperrt" tab: a domain (host and its subdomains) or a link (exact host,
/// path and the paths below it). Always normalized.
public struct BlockedSite: Sendable, Hashable, Comparable {
    /// Longest stored link path in bytes (after normalization).
    public static let maximumPathLength = 2048

    /// `DisabledSites.normalize(host:)` form.
    public let host: String
    /// `nil` for a domain. For a link: `DisabledSites.normalize(path:)` form, starts with "/", no
    /// trailing "/", never empty.
    public let path: String?

    /// Normalizes both parts. `nil` if the host does not normalize or the normalized path is longer than
    /// `maximumPathLength`. A path that normalizes to "" (root) gives a domain entry.
    public init?(host: String, path: String? = nil) {
        guard let normalizedHost = DisabledSites.normalize(host: host) else { return nil }
        self.host = normalizedHost
        if let path {
            let normalizedPath = DisabledSites.normalize(path: path)
            guard normalizedPath.utf8.count <= Self.maximumPathLength else { return nil }
            self.path = normalizedPath.isEmpty ? nil : normalizedPath
        } else {
            self.path = nil
        }
    }

    public var isLink: Bool { path != nil }

    /// "example.com" or "youtube.com/watch".
    public var displayName: String { path.map { host + $0 } ?? host }

    /// Ordered by (host, path ?? ""), so a list of only domains sorts exactly like the old
    /// `[String].sorted()` and a domain sorts before its links.
    public static func < (lhs: BlockedSite, rhs: BlockedSite) -> Bool {
        if lhs.host != rhs.host { return lhs.host < rhs.host }
        return (lhs.path ?? "") < (rhs.path ?? "")
    }
}

/// One row of the website list. `isPaused == true`: kept in the list, no effect on blocking.
public struct BlockedSiteEntry: Sendable, Hashable {
    public let site: BlockedSite
    public var isPaused: Bool

    public init(site: BlockedSite, isPaused: Bool = false) {
        self.site = site
        self.isPaused = isPaused
    }
}

/// One row of the app list. `isPaused == true`: kept in the list, no effect on blocking.
public struct BlockedAppEntry: Sendable, Hashable {
    public let app: LauncherApp
    public var isPaused: Bool

    public init(app: LauncherApp, isPaused: Bool = false) {
        self.app = app
        self.isPaused = isPaused
    }
}

/// Active link entries grouped by host, for the press check. Built on app activation or settings
/// change only, never per event. Pure Swift (no Foundation).
public struct BlockedLinks: Sendable, Equatable {
    public static let none = BlockedLinks()

    private var pathsByHost: [String: [String]]

    public init() {
        pathsByHost = [:]
    }

    /// Keeps only links; domains are ignored.
    public init(_ sites: some Sequence<BlockedSite>) {
        var grouped: [String: [String]] = [:]
        for site in sites {
            guard let path = site.path else { continue }
            grouped[site.host, default: []].append(path)
        }
        pathsByHost = grouped
    }

    public var isEmpty: Bool { pathsByHost.isEmpty }

    /// Normalizes `host` (exact match, no subdomains) and `path`, then `true` if any stored path for
    /// that host covers it. `false` when empty (checked first), for an unknown host, for the root page,
    /// or for a host that does not normalize.
    public func contains(host: String, path: String) -> Bool {
        if pathsByHost.isEmpty { return false }
        guard let normalizedHost = DisabledSites.normalize(host: host),
              let entries = pathsByHost[normalizedHost] else { return false }
        let normalizedPath = DisabledSites.normalize(path: path)
        if normalizedPath.isEmpty { return false }
        return entries.contains { DisabledSites.path(normalizedPath, isWithin: $0) }
    }
}

/// Result of `GestoSettings.addSite(_:)`.
public enum SiteAddOutcome: Equatable, Sendable {
    case added(BlockedSite)
    /// An active identical entry, an active parent domain, or (for links) an active link on the same
    /// host with a covering path exists; nothing changed.
    case alreadyCovered(BlockedSite)
    /// The identical entry existed paused and is now active again.
    case resumed(BlockedSite)
}
