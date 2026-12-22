/// What the agent does for `page-watch` (issue #336), as a state machine without any bus: when it connects, reads,
/// reports and lets go. The agent does what `Action` says. Nothing happens, and no connection exists, before the
/// daemon asks with `page-watch 1`, and `page-watch 0` ends everything again.
///
/// Every `page-watch 1` gives a fresh report, also while the watch already runs, because the daemon asks for it at
/// the moments it needs the page (a new window in front). Events that change the page are bundled into one read
/// after a short pause, and a page that did not change is not reported again.
public struct PageWatchState: Sendable {
    public enum Action: Equatable, Sendable {
        /// Open the connection to the accessibility bus and its subscriptions; answer with `connected`.
        case connect
        /// Close the connection, cancel a running read and the pause timer.
        case disconnect
        /// Read the page now (with the time limit of `AtspiPageQuery.deadlineMilliseconds`); answer with `finished`.
        case query
        /// Start the pause timer (`settleMilliseconds`); answer with `timerFired`.
        case schedule
        /// Tell the daemon: the page, or `nil` for "none".
        case send(PageAddress?)
        /// Ask the registry again for the events whose registration failed; the answer is `eventsComplete`.
        case registerMissingEvents
    }

    /// How long events are collected before the page is read: the address is right once the load is complete.
    public static let settleMilliseconds = 100
    /// The longest pause while events keep coming and the page stays the same: a page that changes its title every
    /// second or a busy browser would otherwise cost a read for every burst. A change of the page still arrives in
    /// about this time.
    public static let maximumSettleMilliseconds = 1000

    /// The pause to use for the next `.schedule`: `settleMilliseconds`, longer (doubled each time, up to
    /// `maximumSettleMilliseconds`) after reads that found the same page again. A change of the page and every
    /// question of the daemon start it again.
    public private(set) var pauseMilliseconds = PageWatchState.settleMilliseconds

    private enum Phase { case idle, connecting, ready, querying }

    private var phase = Phase.idle
    private var isWatching = false
    private var isTimerPending = false
    /// An event came while a read was running: its result may be old.
    private var changedDuringQuery = false
    /// The daemon asked while a read was running: that read may be older than the question.
    private var askedDuringQuery = false
    /// A report is owed, whether the page changed or not (the daemon asked).
    private var mustReport = false
    /// The page last told to the daemon; `.some(nil)` is "none".
    private var lastSent: PageAddress??
    /// The registry refused or failed to register some events. The page is read on request all the same; what is
    /// missing is only the notice of a change. A page that is told stays right until the daemon asks again, which it
    /// does at every focus change and at every press of the trigger button, or of any mouse button when the trigger
    /// is a key, that is passed through on a blocked page. Until then an old block can stand (the page changed
    /// without a notice); it ends with that press, and a page that changed to a blocked one unnoticed counts as
    /// allowed, the safe side. The registrations are asked for again once after a second and with every question.
    private var isMissingEvents = false

    public init() {}

    /// The daemon's `page-watch`.
    public mutating func watch(_ enabled: Bool) -> [Action] {
        guard enabled else {
            guard isWatching || phase != .idle else { return [] }
            self = PageWatchState()
            return [.disconnect]
        }
        isWatching = true
        mustReport = true
        pauseMilliseconds = Self.settleMilliseconds
        switch phase {
        case .idle:
            phase = .connecting
            return [.connect]
        case .connecting:
            return []
        case .ready:
            phase = .querying
            return (isMissingEvents ? [.registerMissingEvents] : []) + [.query]
        case .querying:
            askedDuringQuery = true
            return isMissingEvents ? [.registerMissingEvents] : []
        }
    }

    /// The connection is open (`true`), or could not be opened. `eventsComplete` is `false` if the registry did not
    /// take all the events: the page is read all the same, and the next `page-watch 1` tries the events again.
    public mutating func connected(_ isOpen: Bool, eventsComplete: Bool = true) -> [Action] {
        guard isWatching, phase == .connecting else { return [] }
        guard isOpen else {
            // Told "none" and given up: the next `page-watch 1` tries again.
            self = PageWatchState()
            return [.send(nil), .disconnect]
        }
        isMissingEvents = !eventsComplete
        phase = .querying
        return [.query]
    }

    /// The daemon's question was answered: one more read after the pause. When two windows of the browser change
    /// places, the state `ACTIVE` can still be the old one at the first read; the second read finds the right one. It
    /// is told only if it differs. Called once per answer, so it is no polling.
    public mutating func rereadOnce() -> [Action] {
        guard isWatching, phase == .ready || phase == .querying else { return [] }
        return schedule()
    }

    /// A later try got the missing events registered.
    public mutating func eventsComplete() {
        isMissingEvents = false
    }

    /// The connection is gone while it was wanted (the accessibility bus ended).
    public mutating func connectionLost() -> [Action] {
        guard isWatching else { return [] }
        self = PageWatchState()
        return [.send(nil), .disconnect]
    }

    /// One of the events that can change the page.
    public mutating func event() -> [Action] {
        guard isWatching, phase == .ready || phase == .querying else { return [] }
        if phase == .querying {
            changedDuringQuery = true
            return []
        }
        return schedule()
    }

    /// The pause timer ran out.
    public mutating func timerFired() -> [Action] {
        guard isWatching, isTimerPending else { return [] }
        isTimerPending = false
        guard phase == .ready else {
            if phase == .querying { changedDuringQuery = true }
            return []
        }
        phase = .querying
        return [.query]
    }

    /// The read ended, with the page or with `nil` (not found, failed or cancelled at the time limit).
    public mutating func finished(_ page: PageAddress?) -> [Action] {
        guard isWatching, phase == .querying else { return [] }
        phase = .ready
        if askedDuringQuery {
            // The question came after this read began: its answer may belong to an older window, so it is not told.
            askedDuringQuery = false
            changedDuringQuery = false
            phase = .querying
            return [.query]
        }
        var actions: [Action] = []
        if mustReport || lastSent != .some(page) {
            // A question or a change: events are worth a quick read again.
            pauseMilliseconds = Self.settleMilliseconds
            mustReport = false
            lastSent = .some(page)
            actions.append(.send(page))
        } else {
            pauseMilliseconds = min(pauseMilliseconds * 2, Self.maximumSettleMilliseconds)
        }
        if changedDuringQuery {
            // What was read may be old already; the read after the pause says what is true. The result above is told
            // all the same: if events never stop, an old block would otherwise stay for good.
            changedDuringQuery = false
            actions.append(contentsOf: schedule())
        }
        return actions
    }

    /// The last `send` did not go into the socket (it was full, or only part of the line went). It counts as not told:
    /// it is owed again, and a read after the pause brings it.
    public mutating func sendFailed() -> [Action] {
        guard isWatching, phase == .ready || phase == .querying else { return [] }
        lastSent = nil
        mustReport = true
        return schedule()
    }

    private mutating func schedule() -> [Action] {
        guard !isTimerPending else { return [] }
        isTimerPending = true
        return [.schedule]
    }
}
