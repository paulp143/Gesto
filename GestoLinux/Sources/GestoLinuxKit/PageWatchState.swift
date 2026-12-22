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
        /// Check that the page read last is still the page (the window active, the document shown, the same
        /// address): three calls instead of a whole read. Answer with `quickCheckFinished`.
        case quickCheck
    }

    /// The pause before a quick check: its own and short, because a check is cheap, but not shorter than this, so a
    /// title that changes five times a second costs at most five checks a second.
    public static let quickCheckMilliseconds = 200

    /// The time to give the next `.schedule`: the pause of the full reads while one is due, otherwise the pause of
    /// the quick check.
    public var timerMilliseconds: Int {
        isFullDue ? pauseMilliseconds : Self.quickCheckMilliseconds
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

    private enum Phase { case idle, connecting, ready, querying, confirming }

    private var phase = Phase.idle
    /// The page read last can be confirmed by a quick check (the read found one page, and the agent kept what the
    /// check needs). Only a full read sets it; every event except a new title, and every question, reads in full.
    private var canConfirm = false
    /// A full read is due (an event, a question or a failed check), or only a quick check (titles).
    private var isFullDue = false
    private var isQuickDue = false
    /// A title event came while a full read was running.
    private var nameEventDuringQuery = false
    /// Further reads still allowed while the reads after an answer find no page.
    private var emptyRetries = 0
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

    /// The page of the last read that found one since the daemon last asked anew.
    private var rememberedPage: AtspiPageSnapshot?
    /// A read that started after the pause found a page since then. The first answer to a new question does not
    /// count: the tree can still call the window active that was in front before.
    private var isRememberedPageConfirmed = false
    /// The running read was started by the pause timer.
    private var isSettledRead = false

    /// The page the next read may keep for a window without a document (`AtspiPageQuery`): the context menu of the
    /// browser is such a window. A new question of the daemon (another window in front) forgets it; a recheck and
    /// events do not.
    public var previousPage: AtspiPageSnapshot? {
        isRememberedPageConfirmed ? rememberedPage : nil
    }

    public init() {}

    /// The daemon's `page-watch`.
    public mutating func watch(_ enabled: Bool, isRecheck: Bool = false) -> [Action] {
        guard enabled else {
            guard isWatching || phase != .idle else { return [] }
            self = PageWatchState()
            return [.disconnect]
        }
        isWatching = true
        mustReport = true
        emptyRetries = 0
        pauseMilliseconds = Self.settleMilliseconds
        if !isRecheck {
            // Another window may be in front: nothing read before may stand in for it.
            rememberedPage = nil
            isRememberedPageConfirmed = false
            isSettledRead = false
        }
        switch phase {
        case .idle:
            phase = .connecting
            return [.connect]
        case .connecting:
            return []
        case .ready:
            phase = .querying
            isSettledRead = false
            return (isMissingEvents ? [.registerMissingEvents] : []) + [.query]
        case .querying:
            askedDuringQuery = true
            return isMissingEvents ? [.registerMissingEvents] : []
        case .confirming:
            // A check cannot answer a question: a full read follows it.
            isFullDue = true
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
        guard isWatching, phase == .ready || phase == .querying || phase == .confirming else { return [] }
        // A bad moment (a menu just opened, the window change not through) may outlast this read: one more if it
        // finds no page either. Bounded, so no polling.
        emptyRetries = 1
        if phase == .confirming {
            isFullDue = true
            return []
        }
        return schedule(full: true)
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
        guard isWatching, phase == .ready || phase == .querying || phase == .confirming else { return [] }
        if phase == .querying {
            changedDuringQuery = true
            return []
        }
        if phase == .confirming {
            isFullDue = true
            return []
        }
        return schedule(full: true)
    }

    /// An event that only reports a new title (`object:property-change:accessible-name`). It cannot change the page
    /// by itself: a navigation also raises the load, tab or selection events, which read in full. So with a page that
    /// can be confirmed, a quick check is enough; the check can only confirm, and anything else reads in full.
    public mutating func nameEvent() -> [Action] {
        guard isWatching, phase == .ready || phase == .querying || phase == .confirming else { return [] }
        switch phase {
        case .querying:
            nameEventDuringQuery = true
            return []
        case .confirming:
            isQuickDue = true
            return []
        default:
            return schedule(full: !canConfirm)
        }
    }

    /// The quick check ended: `confirmed` only if the window is still active, the document still shown and the
    /// address the same. Anything else (also an error or a time-out) reads in full at once.
    public mutating func quickCheckFinished(confirmed: Bool) -> [Action] {
        guard isWatching, phase == .confirming else { return [] }
        if !confirmed || isFullDue {
            canConfirm = false
            isFullDue = false
            isQuickDue = false
            changedDuringQuery = false
            phase = .querying
            isSettledRead = false
            return [.query]
        }
        phase = .ready
        if isQuickDue {
            isQuickDue = false
            return schedule(full: false)
        }
        return []
    }

    /// The pause timer ran out.
    public mutating func timerFired() -> [Action] {
        guard isWatching, isTimerPending else { return [] }
        isTimerPending = false
        guard phase == .ready else {
            if phase == .querying { changedDuringQuery = true }
            if phase == .confirming { isFullDue = true }
            return []
        }
        if canConfirm, isQuickDue, !isFullDue {
            isQuickDue = false
            phase = .confirming
            return [.quickCheck]
        }
        isQuickDue = false
        isFullDue = false
        phase = .querying
        isSettledRead = true
        return [.query]
    }

    /// The read ended, with the page or with `nil` (not found, failed or cancelled at the time limit). `canConfirm`:
    /// the agent kept what a quick check needs for this page. `snapshot`: the window, document and address of the
    /// page, which a later window without a document may keep (`previousPage`).
    public mutating func finished(
        _ page: PageAddress?, canConfirm: Bool = false, snapshot: AtspiPageSnapshot? = nil
    ) -> [Action] {
        guard isWatching, phase == .querying else { return [] }
        phase = .ready
        self.canConfirm = canConfirm && page != nil
        if askedDuringQuery {
            // The question came after this read began: its answer may belong to an older window, so it is not told.
            askedDuringQuery = false
            changedDuringQuery = false
            phase = .querying
            isSettledRead = false
            return [.query]
        }
        if page != nil, let snapshot {
            rememberedPage = snapshot
            if isSettledRead { isRememberedPageConfirmed = true }
        } else if isSettledRead, !isRememberedPageConfirmed {
            // The read once more found no page: what the first answer saw is not trusted.
            rememberedPage = nil
        }
        isSettledRead = false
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
            nameEventDuringQuery = false
            actions.append(contentsOf: schedule(full: true))
        } else if nameEventDuringQuery {
            // Only a title came meanwhile: a quick check is enough if the page can be confirmed.
            nameEventDuringQuery = false
            actions.append(contentsOf: schedule(full: !self.canConfirm))
        }
        if page != nil {
            emptyRetries = 0
        } else if emptyRetries > 0 {
            emptyRetries -= 1
            actions.append(contentsOf: schedule(full: true))
        }
        return actions
    }

    /// The last `send` did not go into the socket (it was full, or only part of the line went). It counts as not told:
    /// it is owed again, and a read after the pause brings it.
    public mutating func sendFailed() -> [Action] {
        guard isWatching, phase == .ready || phase == .querying || phase == .confirming else { return [] }
        lastSent = nil
        mustReport = true
        if phase == .confirming {
            isFullDue = true
            return []
        }
        return schedule(full: true)
    }

    private mutating func schedule(full: Bool) -> [Action] {
        if full { isFullDue = true } else { isQuickDue = true }
        guard !isTimerPending else { return [] }
        isTimerPending = true
        return [.schedule]
    }
}
