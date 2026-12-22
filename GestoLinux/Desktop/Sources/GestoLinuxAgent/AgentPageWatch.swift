#if os(Linux)
import CGestoGtk
import Foundation
import GestoAgentProtocol
import GestoLinuxKit

/// Reads the page of the browser in front for the daemon (issue #336), and only while the daemon asks for it with
/// `page-watch 1`. Until then this object holds nothing: no connection to the accessibility bus, no subscription, no
/// call, no timer. `page-watch 0` closes everything again.
///
/// What is read, when and for how long is decided in GestoLinuxKit (`PageWatchState`, `AtspiPageQuery`); this file
/// only connects them to the bus and to GLib timers. A browser that does not answer cannot block the agent: every
/// call is asynchronous, and a read is cancelled after `AtspiPageQuery.deadlineMilliseconds`. Neither the address nor
/// the host is stored beyond the report, printed or logged here, and no error text is written.
///
/// No Swift concurrency: the callbacks come from the GLib main loop, which runs on the main thread.
final class AgentPageWatch {
    /// `false` if the line did not go in whole.
    private let send: (AgentToDaemon) -> Bool
    private var state = PageWatchState()
    private var bus: AgentAtspiBus?
    private var query: AtspiPageQuery?
    /// What a quick check needs of the page of the last full read; `nil` without a page. Host and path only (in the
    /// address of the snapshot), kept only while the watch runs.
    private var snapshot: AtspiPageSnapshot?
    private var confirmation: AtspiPageConfirmation?
    /// Timers cannot be taken back; one that runs after its time has changed (its token differs) does nothing.
    private var settleToken = 0
    private var queryToken = 0
    /// The bus name of the app that held the last page; kept only while the watch runs. Only its events count.
    private var lastPageBus: String?
    /// The daemon asked and the answer is not sent yet: after it, one more read follows.
    private var isAnswering = false
    private var registrationToken = 0
    private var owedNoneToken = 0

    init(send: @escaping (AgentToDaemon) -> Bool) {
        self.send = send
    }

    /// The number of the last question; every report carries it, so the daemon can tell an old answer from a new one.
    private var number = 0

    /// The daemon's `page-watch`, with the number of the question.
    func watch(_ enabled: Bool, number: Int, isRecheck: Bool = false) {
        self.number = number
        isAnswering = enabled
        // A new question: another window, perhaps of another browser, whose events must not be dropped until a read
        // has found its page. The app of the last page is still asked first.
        if enabled && !isRecheck { bus?.setEventSender(nil) }
        perform(state.watch(enabled, isRecheck: isRecheck))
    }

    /// The agent ends: the connection goes with it.
    func stop() {
        perform(state.watch(false))
    }

    private func perform(_ actions: [PageWatchState.Action]) {
        for action in actions {
            switch action {
            case .connect: connect()
            case .disconnect: disconnect()
            case .query: startQuery()
            case .quickCheck: startQuickCheck()
            case .verify: startVerify()
            case .registerMissingEvents: bus?.registerMissingEvents()
            case .schedule: scheduleSettle()
            case .send(let page):
                let message = page.map { AgentToDaemon.page(number: number, host: $0.host, path: $0.path) }
                    ?? .pageNone(number: number)
                // A line that did not go in whole was not told: it is owed again.
                if !send(message) {
                    let next = state.sendFailed()
                    // The watch is over (the connection was lost) and "none" did not go in: it is owed, once more.
                    if next.isEmpty, page == nil { sendNoneAgainOnce() } else { perform(next) }
                } else {
                    state.sent()
                    // A "none" that was still owed is covered by this report.
                    owedNoneToken += 1
                    if isAnswering {
                        // Once per answer: the first read can be older than the window change that caused the
                        // question. A confirmed check has its own follow-up.
                        isAnswering = false
                        if state.sendNeedsReread { perform(state.rereadOnce()) }
                    }
                }
            }
        }
    }

    // MARK: Connection

    private func connect() {
        let bus = AgentAtspiBus(
            connected: { [unowned self] isOpen, eventsComplete in
                AgentPageDiagnostics.connection(isOpen: isOpen, missingEvents: self.bus?.failedEvents ?? 0)
                perform(state.connected(isOpen, eventsComplete: eventsComplete))
                if isOpen && !eventsComplete { retryRegistrationOnce() }
            },
            // An event that can change the page, or the end of the connection: then no page, until the daemon asks again.
            event: { [unowned self] kind in
                switch kind {
                case Int32(GESTO_ATSPI_LOST): perform(state.connectionLost())
                case Int32(GESTO_ATSPI_EVENTS_COMPLETE): state.eventsComplete()
                case Int32(GESTO_ATSPI_NAME_EVENT): perform(state.nameEvent())
                default: perform(state.event())
                }
            }
        )
        self.bus = bus
    }

    /// "None" that could not be sent after the loss of the connection is sent once more after a second, unless the
    /// daemon asked again by then (a new question has its own answer). A block must not stand because one line was lost.
    private func sendNoneAgainOnce() {
        owedNoneToken += 1
        let token = owedNoneToken
        let owedNumber = number
        after(milliseconds: 1000) { [weak self] in
            guard let self, token == self.owedNoneToken, owedNumber == self.number else { return }
            _ = self.send(.pageNone(number: owedNumber))
        }
    }

    /// Events that the registry refused at the start are asked for once more after a second, not at once (it may
    /// have been busy). One try, no polling; a later `page-watch 1` tries again as well.
    private func retryRegistrationOnce() {
        registrationToken += 1
        let token = registrationToken
        after(milliseconds: 1000) { [weak self] in
            guard let self, token == self.registrationToken else { return }
            self.bus?.registerMissingEvents()
        }
    }

    private func disconnect() {
        registrationToken += 1
        isAnswering = false
        settleToken += 1
        queryToken += 1
        lastPageBus = nil
        let running = query
        query = nil
        let checking = confirmation
        confirmation = nil
        snapshot = nil
        let closing = bus
        bus = nil
        // Cancelled first: its end reports into a state that no longer waits for it.
        running?.cancel()
        checking?.cancel()
        closing?.close()
    }

    // MARK: Reading

    private func startQuery() {
        guard let bus else { return }
        queryToken += 1
        let token = queryToken
        // The app that held the last page is asked first, alone if its window is the active one.
        let previous = state.previousPage
        let running = AtspiPageQuery(backend: bus, preferredBus: lastPageBus, previous: previous)
        query = running
        running.start { [unowned self] page in
            guard token == queryToken else { return }
            // Ends the time limit of this read: a later timer finds another token.
            queryToken += 1
            query = nil
            if page != nil {
                lastPageBus = running.successfulBus
                // Set after every page, because a new question takes the filter off again.
                self.bus?.setEventSender(lastPageBus)
            }
            if let outcome = running.outcome {
                AgentPageDiagnostics.read(
                    outcome, foundPage: page != nil, mayKeep: previous != nil, pauseMilliseconds: state.pauseMilliseconds,
                    cause: state.readCause
                )
            }
            snapshot = page == nil ? nil : running.snapshot
            // A page read below a menu cannot be confirmed by a quick check: its window is not the active one.
            perform(state.finished(page, canConfirm: snapshot != nil && running.canBeConfirmed, snapshot: snapshot))
        }
        // The whole read has a limit; a browser that hangs ends it as "no page" until the next event.
        guard query === running else { return }
        after(milliseconds: UInt32(AtspiPageQuery.deadlineMilliseconds)) { [weak self] in
            guard let self, token == self.queryToken else { return }
            // The page found by then counts if it is the only one.
            self.query?.expire()
        }
    }

    /// The quick check after an event that only reports a new title: three calls about the page of the last full read.
    /// Not confirmed (also by a time-out) reads in full at once.
    private func startQuickCheck() {
        guard let bus, let snapshot else {
            perform(state.quickCheckFinished(confirmed: false))
            return
        }
        queryToken += 1
        let token = queryToken
        let check = AtspiPageConfirmation(backend: bus, snapshot: snapshot)
        confirmation = check
        check.start { [unowned self] confirmed in
            guard token == queryToken else { return }
            queryToken += 1
            confirmation = nil
            AgentPageDiagnostics.check("quick-check", confirmed: confirmed, cause: .event)
            perform(state.quickCheckFinished(confirmed: confirmed))
        }
        guard confirmation === check else { return }
        after(milliseconds: UInt32(AtspiPageQuery.deadlineMilliseconds)) { [weak self] in
            guard let self, token == self.queryToken else { return }
            self.confirmation?.expire()
        }
    }

    /// The check of the kept page by the way to it: what a recheck and the pause after it need instead of a whole read.
    private func startVerify() {
        guard let bus, let kept = state.previousPage else {
            perform(state.verifyFinished(confirmed: false))
            return
        }
        queryToken += 1
        let token = queryToken
        let check = AtspiPageConfirmation(backend: bus, snapshot: kept, kind: .activePath)
        confirmation = check
        check.start { [unowned self] confirmed in
            guard token == queryToken else { return }
            queryToken += 1
            confirmation = nil
            AgentPageDiagnostics.check("path-check", confirmed: confirmed, cause: state.readCause)
            perform(state.verifyFinished(confirmed: confirmed))
        }
        guard confirmation === check else { return }
        after(milliseconds: UInt32(AtspiPageQuery.deadlineMilliseconds)) { [weak self] in
            guard let self, token == self.queryToken else { return }
            self.confirmation?.expire()
        }
    }

    private func scheduleSettle() {
        settleToken += 1
        let token = settleToken
        // Longer while events keep coming and nothing changes (the state decides); short for a quick check.
        after(milliseconds: UInt32(state.timerMilliseconds)) { [weak self] in
            guard let self, token == self.settleToken else { return }
            self.perform(self.state.timerFired())
        }
    }

    private func after(milliseconds: UInt32, _ action: @escaping () -> Void) {
        let box = Unmanaged.passRetained(ActionBox(action)).toOpaque()
        _ = gesto_timeout_once(milliseconds, { context in
            guard let context else { return }
            Unmanaged<ActionBox>.fromOpaque(context).takeUnretainedValue().action()
        }, box, { context in
            if let context { Unmanaged<ActionBox>.fromOpaque(context).release() }
        })
    }
}

private final class ActionBox {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
}

/// The accessibility bus as `AtspiBackend`: every call goes through `gesto_atspi_call`. Created only when the daemon
/// asks for the page, it connects at once; `close` cancels everything that is still under way.
private final class AgentAtspiBus: AtspiBackend {
    let root = AtspiNodeRef(bus: "org.a11y.atspi.Registry", path: "/org/a11y/atspi/accessible/root")

    private var handle: UnsafeMutableRawPointer?

    private final class Callbacks {
        let connected: (_ isOpen: Bool, _ eventsComplete: Bool) -> Void
        /// `GESTO_ATSPI_EVENT`, `GESTO_ATSPI_LOST` or `GESTO_ATSPI_EVENTS_COMPLETE`.
        let event: (Int32) -> Void
        init(connected: @escaping (Bool, Bool) -> Void, event: @escaping (Int32) -> Void) {
            self.connected = connected
            self.event = event
        }
    }

    init(connected: @escaping (Bool, Bool) -> Void, event: @escaping (Int32) -> Void) {
        let callbacks = Callbacks(connected: connected, event: event)
        let connectedContext = Unmanaged.passRetained(callbacks).toOpaque()
        let eventContext = Unmanaged.passRetained(callbacks).toOpaque()
        handle = gesto_atspi_open({ context, state in
            guard let context else { return }
            // 0: no connection, 1: open with all events, 2: open, some events missing.
            Unmanaged<Callbacks>.fromOpaque(context).takeUnretainedValue().connected(state != 0, state == 1)
        }, connectedContext, { context in
            if let context { Unmanaged<Callbacks>.fromOpaque(context).release() }
        }, { context, kind in
            guard let context else { return }
            Unmanaged<Callbacks>.fromOpaque(context).takeUnretainedValue().event(kind)
        }, eventContext, { context in
            if let context { Unmanaged<Callbacks>.fromOpaque(context).release() }
        })
    }

    /// From now on only the events of this bus name (the browser of the page) are reported; `nil`: all.
    func setEventSender(_ name: String?) {
        guard let handle else { return }
        if let name { gesto_atspi_set_event_sender(handle, name) } else { gesto_atspi_set_event_sender(handle, nil) }
    }

    /// Asks the registry again for the events that were refused.
    func registerMissingEvents() {
        gesto_atspi_register_missing(handle)
    }

    /// Bit mask of the events whose registration is missing, for the diagnostic line only.
    var failedEvents: Int {
        Int(gesto_atspi_failed_events(handle))
    }

    func close() {
        guard let handle else { return }
        self.handle = nil
        gesto_atspi_close(handle)
    }

    // MARK: AtspiBackend

    func children(of node: AtspiNodeRef, timeoutMilliseconds: Int, completion: @escaping (AtspiResult<[AtspiNodeRef]>) -> Void) {
        call(GESTO_ATSPI_CHILDREN, node, timeoutMilliseconds) { reply in
            guard reply.isOK else { return completion(.failure(.unavailable)) }
            var nodes: [AtspiNodeRef] = []
            var index = 0
            while index + 1 < reply.strings.count {
                nodes.append(AtspiNodeRef(bus: reply.strings[index], path: reply.strings[index + 1]))
                index += 2
            }
            completion(.success(nodes))
        }
    }

    func roleName(of node: AtspiNodeRef, completion: @escaping (AtspiResult<String>) -> Void) {
        call(GESTO_ATSPI_ROLE_NAME, node) { reply in
            if reply.isOK, let role = reply.strings.first { completion(.success(role)) } else { completion(.failure(.unavailable)) }
        }
    }

    func state(of node: AtspiNodeRef, timeoutMilliseconds: Int, completion: @escaping (AtspiResult<UInt64>) -> Void) {
        call(GESTO_ATSPI_STATE, node, timeoutMilliseconds) { reply in
            if reply.isOK { completion(.success(reply.number)) } else { completion(.failure(.unavailable)) }
        }
    }

    func uri(of node: AtspiNodeRef, completion: @escaping (AtspiResult<String?>) -> Void) {
        call(GESTO_ATSPI_DOCUMENT_URI, node) { reply in
            guard reply.isOK else { return completion(.failure(.unavailable)) }
            let uri = reply.strings.first ?? ""
            completion(.success(uri.isEmpty ? nil : uri))
        }
    }

    func touch(_ node: AtspiNodeRef, completion: @escaping (AtspiResult<Void>) -> Void) {
        call(GESTO_ATSPI_RELATIONS, node) { reply in
            completion(reply.isOK ? .success(()) : .failure(.unavailable))
        }
    }

    // MARK: Calls

    private struct Reply {
        let isOK: Bool
        let number: UInt64
        let strings: [String]
    }

    private final class ReplyBox {
        let handler: (Reply) -> Void
        init(_ handler: @escaping (Reply) -> Void) { self.handler = handler }
    }

    private func call(
        _ kind: Int, _ node: AtspiNodeRef, _ timeoutMilliseconds: Int = AtspiPageQuery.callMilliseconds,
        _ handler: @escaping (Reply) -> Void
    ) {
        guard let handle else {
            handler(Reply(isOK: false, number: 0, strings: []))
            return
        }
        let box = Unmanaged.passRetained(ReplyBox(handler)).toOpaque()
        gesto_atspi_call(handle, Int32(kind), node.bus, node.path, Int32(timeoutMilliseconds), { context, ok, number, count, strings in
            guard let context else { return }
            var values: [String] = []
            if ok != 0, let strings {
                for index in 0..<Int(count) { values.append(String(cString: strings[index]!)) }
            }
            Unmanaged<ReplyBox>.fromOpaque(context).takeUnretainedValue().handler(
                Reply(isOK: ok != 0, number: UInt64(number), strings: values)
            )
        }, box, { context in
            if let context { Unmanaged<ReplyBox>.fromOpaque(context).release() }
        })
    }
}
#endif
