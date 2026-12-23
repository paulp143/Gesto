import GestoCore

/// Which page in front blocks the gestures (issue #336), as a state machine without any bus. The daemon asks the
/// agent for the page (`page-watch`) only while it can matter: the switch is on, the list has an active entry and a
/// Chromium browser is in front. What the agent reports is checked with the rules of GestoCore (`ActiveSiteGate`).
///
/// An unknown page is allowed: every doubt ends as "not blocked", so a failed read never takes gestures away. Every
/// change of focus allows first and then asks for a fresh report. The caller does what `Action` says.
public struct PageGate: Sendable {
    public enum Action: Equatable, Sendable {
        /// The page in front is blocked (`true`) or not.
        case blocked(Bool)
        /// Tell the agent `page-watch` 1 or 0. Every 1 gives a fresh report.
        case watch(Bool)
        /// Tell the agent `page-recheck`: a fresh report while the window in front did not change.
        case recheck
    }

    /// `true` while the page in front is blocked.
    public private(set) var isBlocked = false

    private var isEnabled = false
    private var sites: Set<String> = []
    private var links = BlockedLinks.none
    private var isBrowserInFront = false
    /// Gestures run, which is not so during a pause.
    private var isRunning = true
    /// The last `page-watch` that was sent: whether the agent is asked.
    private var isWatching = false
    private var lastPage: ActivePage?

    public init() {}

    /// Gestures run, the switch is on, the list has an active entry and a Chromium browser is in front.
    public var wantsWatch: Bool {
        isRunning && isEnabled && (!sites.isEmpty || !links.isEmpty) && isBrowserInFront
    }

    /// Gestures run (`true`) or are paused. A pause ends the watch, and nothing is read while it lasts, but the
    /// verdict stays: after the resume the page counts as blocked until the fresh report says otherwise.
    public mutating func running(_ isRunning: Bool) -> [Action] {
        guard isRunning != self.isRunning else { return [] }
        self.isRunning = isRunning
        if !isRunning {
            guard self.isWatching else { return [] }
            self.isWatching = false
            return [.watch(false)]
        }
        return wantsWatch ? [ask()] : []
    }

    /// A press of the mouse button was let through on a blocked page: the page may be another one by now (a web app
    /// that changes only its path raises no event), so the agent is asked again. Nothing on a page that is not blocked.
    public mutating func recheck() -> [Action] {
        guard isBlocked, wantsWatch else { return [] }
        isWatching = true
        return [.recheck]
    }

    /// The settings changed. Only the switch and the list matter; anything else changes nothing.
    public mutating func configure(_ settings: GestoSettings) -> [Action] {
        let nextSites = settings.disabledSites
        let nextLinks = settings.activeBlockedLinks
        let enabled = settings.linuxSiteBlockingEnabled
        guard enabled != isEnabled || nextSites != sites || nextLinks != links else { return [] }
        isEnabled = enabled
        sites = nextSites
        links = nextLinks
        guard wantsWatch else { return release() }
        // The list changed under a page that is known: its verdict may be another one now.
        var actions = verdict(of: lastPage)
        actions.append(ask())
        return actions
    }

    /// The window in front changed, to another window or another app (`nil`: none).
    public mutating func focusChanged(app: String?) -> [Action] {
        isBrowserInFront = app.map(ChromiumBrowsers.contains) ?? false
        lastPage = nil
        var actions = allow()
        if wantsWatch {
            actions.append(ask())
        } else if isWatching {
            isWatching = false
            actions.append(.watch(false))
        }
        return actions
    }

    /// A report of the agent: the page, or `nil` for none (not readable, no web page, the connection was lost).
    public mutating func page(_ page: ActivePage?) -> [Action] {
        guard wantsWatch else { return [] }
        lastPage = page
        return verdict(of: page)
    }

    /// The agent started (again): it knows nothing of the watch, and a block it left is not trusted.
    public mutating func agentRestarted() -> [Action] {
        isWatching = false
        lastPage = nil
        var actions = allow()
        if wantsWatch { actions.append(ask()) }
        return actions
    }

    /// The agent is gone: nothing reports any more, so nothing stays blocked.
    public mutating func agentGone() -> [Action] {
        isWatching = false
        lastPage = nil
        return allow()
    }

    // MARK: Helpers

    private mutating func ask() -> Action {
        isWatching = true
        return .watch(true)
    }

    /// The watch ends and nothing stays blocked.
    private mutating func release() -> [Action] {
        var actions = allow()
        if isWatching {
            isWatching = false
            actions.append(.watch(false))
        }
        return actions
    }

    private mutating func allow() -> [Action] {
        guard isBlocked else { return [] }
        isBlocked = false
        return [.blocked(false)]
    }

    private mutating func verdict(of page: ActivePage?) -> [Action] {
        let blocked = !ActiveSiteGate.gesturesAllowed(page: page, disabledSites: sites, disabledLinks: links)
        guard blocked != isBlocked else { return [] }
        isBlocked = blocked
        return [.blocked(blocked)]
    }
}
