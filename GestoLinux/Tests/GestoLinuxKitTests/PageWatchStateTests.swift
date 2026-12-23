import Testing
@testable import GestoLinuxKit

@Suite("Page watch state")
struct PageWatchStateTests {
    private let first = PageAddress(host: "example.com", path: "/a")
    private let second = PageAddress(host: "example.com", path: "/b")

    /// Watching, connected, read once and reported.
    private func watching() -> PageWatchState {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first)
        return state
    }

    @Test func nothingHappensUntilTheDaemonAsks() {
        var state = PageWatchState()
        #expect(state.event().isEmpty)
        #expect(state.timerFired().isEmpty)
        #expect(state.connected(true).isEmpty)
        #expect(state.finished(first).isEmpty)
        #expect(state.connectionLost().isEmpty)
        #expect(state.watch(false).isEmpty)
    }

    @Test func theFirstRequestConnectsReadsAndReports() {
        var state = PageWatchState()
        #expect(state.watch(true) == [.connect])
        #expect(state.connected(true) == [.query])
        #expect(state.finished(first) == [.send(first)])
    }

    @Test func everyRequestGivesAFreshReportAlsoForTheSamePage() {
        var state = watching()
        #expect(state.watch(true) == [.query])
        #expect(state.finished(first) == [.send(first)])
        #expect(state.watch(true) == [.query])
        #expect(state.finished(nil) == [.send(nil)])
        #expect(state.watch(true) == [.query])
        #expect(state.finished(nil) == [.send(nil)])
    }

    @Test func aRequestWhileConnectingWaitsForTheConnection() {
        var state = PageWatchState()
        _ = state.watch(true)
        #expect(state.watch(true).isEmpty)
        #expect(state.connected(true) == [.query])
    }

    @Test func aRequestDuringAReadReadsAgainAndReportsOnlyThat() {
        var state = watching()
        _ = state.watch(true)
        #expect(state.watch(true).isEmpty)
        // The read that started before the question may be older than it.
        #expect(state.finished(first) == [.query])
        #expect(state.finished(second) == [.send(second)])
    }

    @Test func eventsAreBundledIntoOneReadAfterThePause() {
        var state = watching()
        #expect(state.event() == [.schedule])
        #expect(state.event().isEmpty)
        #expect(state.timerFired() == [.query])
        #expect(state.timerFired().isEmpty)
        #expect(state.finished(second) == [.send(second)])
    }

    /// A result that is new is told even if more events came while it was read, and then it is read again after the
    /// pause: an old block must not stay because something keeps changing (Chromium reports a changed name for every
    /// node, and the subscription has no filter on the sender).
    @Test func anEventDuringAReadStillReportsWhatIsNewAndReadsAgainAfterAPause() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.event().isEmpty)
        #expect(state.event().isEmpty)
        #expect(state.finished(second) == [.send(second), .schedule])
        #expect(state.timerFired() == [.query])
        // Nothing new the second time: nothing is told again.
        #expect(state.finished(second).isEmpty)
    }

    @Test func aContinuousStreamOfEventsStillGetsEveryNewResultThrough() {
        var state = watching()
        var told: [PageAddress?] = []
        let pages: [PageAddress?] = [second, nil, first, second]
        _ = state.event()
        for page in pages {
            // Every read is hit by an event, again and again.
            _ = state.timerFired()
            _ = state.event()
            for case .send(let sent) in state.finished(page) { told.append(sent) }
        }
        #expect(told == pages)
    }

    @Test func anOwedReportIsSentEvenIfAnEventCameDuringTheRead() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.event()
        #expect(state.finished(first) == [.send(first), .schedule])
    }

    @Test func aRequestWhileThePauseTimerRunsReadsAtOnce() {
        var state = watching()
        #expect(state.event() == [.schedule])
        #expect(state.watch(true) == [.query])
        // The old timer runs out during the read: it asks for another read after this one.
        #expect(state.timerFired().isEmpty)
        #expect(state.finished(first) == [.send(first), .schedule])
        #expect(state.timerFired() == [.query])
    }

    @Test func switchingOffAndAtOnceOnAgainIgnoresTheLateAnswerOfTheOldRead() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.watch(false) == [.disconnect])
        #expect(state.watch(true) == [.connect])
        // The old read answers late, while the new connection is still being made.
        #expect(state.finished(second).isEmpty)
        #expect(state.connected(true) == [.query])
        #expect(state.finished(first) == [.send(first)])
    }

    @Test func aPageThatDidNotChangeIsNotReportedAgain() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(first).isEmpty)
        _ = state.event()
        _ = state.timerFired()
        // The page is gone after an event: one more read follows (see aKnownPageLostByAnEventIsReadOnceMoreAndNoMore).
        #expect(state.finished(nil) == [.send(nil), .schedule])
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(nil).isEmpty)
    }

    @Test func aReadThatEndsAsNoPageIsReportedAsNone() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        #expect(state.finished(nil) == [.send(nil)])
    }

    /// A report that did not go into the socket (full, or only half written) is not a report that was told: it is
    /// owed again, and a read after a pause brings it.
    @Test func aReportThatCouldNotBeSentIsOwedAgain() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(second) == [.send(second)])
        #expect(state.sendFailed() == [.schedule])
        #expect(state.timerFired() == [.query])
        // The same page as before, and still told: the first attempt never arrived.
        #expect(state.finished(second) == [.send(second)])
        // Now it did: nothing more.
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(second).isEmpty)
    }

    @Test func aFailureWithoutTheWatchChangesNothing() {
        var state = PageWatchState()
        #expect(state.sendFailed().isEmpty)
    }

    @Test func switchingOffDisconnectsAndForgetsEverything() {
        var state = watching()
        _ = state.event()
        #expect(state.watch(false) == [.disconnect])
        #expect(state.event().isEmpty)
        #expect(state.timerFired().isEmpty)
        #expect(state.finished(second).isEmpty)
        #expect(state.connected(true).isEmpty)
        #expect(state.watch(false).isEmpty)
        // A new request starts from nothing: it connects again and reports even the page that was told before.
        #expect(state.watch(true) == [.connect])
        #expect(state.connected(true) == [.query])
        #expect(state.finished(first) == [.send(first)])
    }

    @Test func switchingOffWhileConnectingDisconnects() {
        var state = PageWatchState()
        _ = state.watch(true)
        #expect(state.watch(false) == [.disconnect])
        #expect(state.connected(true).isEmpty)
    }

    @Test func aFailedConnectionReportsNoPageAndTriesAgainWithTheNextRequest() {
        var state = PageWatchState()
        _ = state.watch(true)
        #expect(state.connected(false) == [.send(nil), .disconnect])
        #expect(state.event().isEmpty)
        #expect(state.watch(true) == [.connect])
    }

    @Test func aLostConnectionReportsNoPageAndTriesAgainWithTheNextRequest() {
        var state = watching()
        #expect(state.connectionLost() == [.send(nil), .disconnect])
        #expect(state.event().isEmpty)
        #expect(state.watch(true) == [.connect])
    }

    // MARK: The quick check for events that only report a new title

    /// Connected, read once with a page that a quick check can confirm, and reported.
    private func confirmable() -> PageWatchState {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, canConfirm: true)
        return state
    }

    @Test func aTitleEventAfterAConfirmablePageStartsAQuickCheckAfterItsOwnShortPause() {
        var state = confirmable()
        #expect(state.nameEvent() == [.schedule])
        #expect(state.timerMilliseconds == PageWatchState.quickCheckMilliseconds)
        #expect(state.timerFired() == [.quickCheck])
        // Confirmed: nothing is told, nothing is read in full.
        #expect(state.quickCheckFinished(confirmed: true).isEmpty)
        #expect(state.nameEvent() == [.schedule])
    }

    @Test func aCheckThatDoesNotConfirmFallsBackToTheFullReadAtOnce() {
        var state = confirmable()
        _ = state.nameEvent()
        _ = state.timerFired()
        #expect(state.quickCheckFinished(confirmed: false) == [.query])
        // The full read tells what it found, like any read after a change.
        #expect(state.finished(second, canConfirm: true) == [.send(second)])
    }

    @Test func otherEventsAndQuestionsAlwaysReadInFull() {
        var state = confirmable()
        #expect(state.event() == [.schedule])
        #expect(state.timerMilliseconds == state.pauseMilliseconds)
        #expect(state.timerFired() == [.query])
        _ = state.finished(first, canConfirm: true)
        #expect(state.watch(true) == [.query])
    }

    @Test func aFullEventBesideATitleEventWinsAndReadsInFull() {
        var state = confirmable()
        _ = state.nameEvent()
        #expect(state.event().isEmpty, "the timer is pending already")
        #expect(state.timerFired() == [.query])
    }

    @Test func withoutAConfirmablePageATitleEventReadsInFull() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first)
        #expect(state.nameEvent() == [.schedule])
        #expect(state.timerFired() == [.query])
        // A read that found no page cannot be confirmed either.
        // The known page is gone after an event read: the one more read is already due, in full, and covers the title.
        #expect(state.finished(nil, canConfirm: true) == [.send(nil), .schedule])
        #expect(state.nameEvent().isEmpty)
        #expect(state.timerFired() == [.query])
        // Also with `canConfirm` the read without a page leaves nothing for a quick check.
        #expect(state.finished(nil, canConfirm: true).isEmpty)
        #expect(state.nameEvent() == [.schedule])
        #expect(state.timerMilliseconds == state.pauseMilliseconds)
        #expect(state.timerFired() == [.query])
    }

    @Test func aQuestionDuringACheckReadsInFullAfterIt() {
        var state = confirmable()
        _ = state.nameEvent()
        _ = state.timerFired()
        #expect(state.watch(true).isEmpty)
        #expect(state.quickCheckFinished(confirmed: true) == [.query])
        #expect(state.finished(first, canConfirm: true) == [.send(first)])
    }

    /// An event during a check is looked at after the pause, like any event, not at once.
    @Test func aFullEventDuringACheckReadsAgainAfterThePause() {
        var state = confirmable()
        _ = state.nameEvent()
        _ = state.timerFired()
        #expect(state.event().isEmpty)
        #expect(state.quickCheckFinished(confirmed: true) == [.schedule])
        #expect(state.timerFired() == [.query], "without a kept page the event reads in full")
    }

    @Test func titleEventsDuringACheckAreCoveredByTheNextOne() {
        var state = confirmable()
        _ = state.nameEvent()
        _ = state.timerFired()
        #expect(state.nameEvent().isEmpty)
        #expect(state.quickCheckFinished(confirmed: true) == [.schedule])
    }

    @Test func aTitleEventDuringAFullReadChecksQuicklyAfterwardsIfItCanBeConfirmed() {
        var state = confirmable()
        _ = state.watch(true)
        #expect(state.nameEvent().isEmpty)
        #expect(state.finished(first, canConfirm: true) == [.send(first), .schedule])
        #expect(state.timerMilliseconds == PageWatchState.quickCheckMilliseconds)
        #expect(state.timerFired() == [.quickCheck])
    }

    @Test func theQuickPauseIsShorterThanTheDeadlineAndNotShorterThan200() {
        #expect(PageWatchState.quickCheckMilliseconds == 200)
        #expect(PageWatchState.quickCheckMilliseconds < AtspiPageQuery.deadlineMilliseconds)
    }

    @Test func aLostConnectionForgetsWhatCouldBeConfirmed() {
        var state = confirmable()
        _ = state.connectionLost()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first)
        #expect(state.nameEvent() == [.schedule])
        #expect(state.timerFired() == [.query])
    }

    // MARK: One more read after an answer

    @Test func rereadingOnceAfterAnAnswerStartsATimerAndReadsAgainAfterIt() {
        var state = watching()
        #expect(state.rereadOnce() == [.schedule])
        #expect(state.timerFired() == [.query])
        // What the second read finds is told only if it differs from the first.
        #expect(state.finished(first).isEmpty)
        #expect(state.rereadOnce() == [.schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(second) == [.send(second)])
    }

    @Test func rereadingNeedsAWatchAndAConnection() {
        var idle = PageWatchState()
        #expect(idle.rereadOnce().isEmpty)
        var connecting = PageWatchState()
        _ = connecting.watch(true)
        #expect(connecting.rereadOnce().isEmpty)
    }

    /// A question of the daemon can come at a bad moment (a menu is open, the window change is not through): when the
    /// answer and the read after it both find no page, one more read follows, and no more.
    @Test func noPageAfterAQuestionIsReadOnceMoreAndNoMore() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        #expect(state.finished(nil) == [.send(nil)])
        #expect(state.rereadOnce() == [.schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(nil) == [.schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(nil).isEmpty)
    }

    @Test func aPageFoundByTheReadAfterTheAnswerNeedsNoFurtherRead() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(nil)
        _ = state.rereadOnce()
        _ = state.timerFired()
        #expect(state.finished(first) == [.send(first)])
    }

    /// A known page that an event read finds gone gets exactly one more read, and a second "none" is final.
    @Test func aKnownPageLostByAnEventIsReadOnceMoreAndNoMore() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(nil) == [.send(nil), .schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(nil).isEmpty)
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(nil).isEmpty)
    }

    /// The one more read finds the page again: it is told, and the earlier "none" stays as it was sent.
    @Test func thePageFoundByTheRetryAfterAnEventIsTold() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(nil) == [.send(nil), .schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(second) == [.send(second)])
    }

    /// An event with a kept page runs a check first; the full read after a failed one is still the event's read.
    @Test func aKnownPageLostThroughAFailedCheckOfTheWayIsReadOnceMoreAndNoMore() {
        var state = checkable()
        _ = state.event()
        #expect(state.timerFired() == [.verify])
        #expect(state.verifyFinished(confirmed: false) == [.query])
        #expect(state.finished(nil) == [.send(nil), .schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(nil).isEmpty)
        #expect(state.timerFired().isEmpty)
    }

    @Test func aKnownPageLostThroughAFailedQuickCheckIsReadOnceMoreAndNoMore() {
        var state = checkable(canConfirm: true)
        _ = state.nameEvent()
        #expect(state.timerFired() == [.quickCheck])
        #expect(state.quickCheckFinished(confirmed: false) == [.query])
        #expect(state.finished(nil) == [.send(nil), .schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(nil).isEmpty)
        #expect(state.timerFired().isEmpty)
    }

    @Test func aPageLostThroughAFailedRecheckIsNotRetried() {
        var state = checkable()
        #expect(state.watch(true, isRecheck: true) == [.verify])
        #expect(state.verifyFinished(confirmed: false) == [.query])
        #expect(state.finished(nil) == [.send(nil)])
    }

    @Test func aPageLostAfterAQuestionThatCameDuringAnEventCheckIsNotRetried() {
        var state = checkable()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.watch(true).isEmpty)
        #expect(state.verifyFinished(confirmed: true) == [.query])
        #expect(state.finished(nil) == [.send(nil)])
    }

    /// A question that finds no page is not retried by the state: the daemon asks again when it needs the page.
    @Test func aQuestionLosingTheKnownPageIsNotRetried() {
        var state = watching()
        #expect(state.watch(true) == [.query])
        #expect(state.finished(nil) == [.send(nil)])
    }

    // MARK: The page a window without a document may keep

    private var snapshot: AtspiPageSnapshot {
        AtspiPageSnapshot(
            window: AtspiNodeRef(bus: ":1.1", path: "/window"), document: AtspiNodeRef(bus: ":1.1", path: "/document"),
            address: first
        )
    }

    /// Asked, answered with a page and read once more with the same page.
    private func keeping() -> PageWatchState {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, snapshot: snapshot)
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.finished(first, snapshot: snapshot)
        return state
    }

    @Test func aPageIsKeptOnlyAfterTheReadOnceMoreFoundIt() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, snapshot: snapshot)
        #expect(state.previousPage == nil, "the first answer may show the old window")
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.finished(first, snapshot: snapshot)
        #expect(state.previousPage == snapshot)
    }

    @Test func aReadOnceMoreWithoutAPageForgetsTheFirstAnswer() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, snapshot: snapshot)
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.finished(nil)
        #expect(state.previousPage == nil)
        // The one further read finds a page: that one was read after a pause and counts.
        _ = state.timerFired()
        _ = state.finished(first, snapshot: snapshot)
        #expect(state.previousPage == snapshot)
    }

    @Test func rechecksAndReadsWithoutAPageKeepIt() {
        var state = keeping()
        _ = state.event()
        _ = state.timerFired()
        _ = state.finished(nil)
        #expect(state.previousPage == snapshot)
        _ = state.watch(true, isRecheck: true)
        #expect(state.previousPage == snapshot)
    }

    @Test func aNewQuestionAndTheEndOfTheWatchForgetThePage() {
        var state = keeping()
        _ = state.watch(true)
        #expect(state.previousPage == nil)
        var other = keeping()
        _ = other.watch(false)
        #expect(other.previousPage == nil)
        var lost = keeping()
        _ = lost.connectionLost()
        #expect(lost.previousPage == nil)
    }

    /// A read that is repeated at once, because the daemon asked while it ran, did not wait and does not count.
    @Test func theReadStartedAtOnceForAQuestionDuringAReadDoesNotCount() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.watch(true)
        #expect(state.finished(first, snapshot: snapshot) == [.query])
        _ = state.finished(first, snapshot: snapshot)
        #expect(state.previousPage == nil)
    }

    // MARK: Cheap rechecks

    /// A page that can be checked without a whole read, confirmed as kept.
    private func checkable(canConfirm: Bool = false) -> PageWatchState {
        var state = PageWatchState()
        let kept = AtspiPageSnapshot(
            window: snapshot.window, document: snapshot.document, address: first,
            path: [AtspiPathStep(node: snapshot.window, children: [snapshot.document])]
        )
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, canConfirm: canConfirm, snapshot: kept)
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.finished(first, canConfirm: canConfirm, snapshot: kept)
        return state
    }

    @Test func aRecheckOfAKeptPageChecksItAndOnceMoreAfterThePauseWithoutAWholeRead() {
        var state = checkable()
        #expect(state.watch(true, isRecheck: true) == [.verify])
        #expect(state.verifyFinished(confirmed: true) == [.send(first), .schedule])
        #expect(state.timerFired() == [.verify])
        #expect(state.verifyFinished(confirmed: true).isEmpty)
        #expect(state.timerFired().isEmpty)
    }

    @Test func aCheckThatFailsReadsInFull() {
        var state = checkable()
        _ = state.watch(true, isRecheck: true)
        #expect(state.verifyFinished(confirmed: false) == [.query])
        #expect(state.finished(second) == [.send(second)])
    }

    @Test func aNewQuestionDuringACheckReadsInFull() {
        var state = checkable()
        _ = state.watch(true, isRecheck: true)
        #expect(state.watch(true).isEmpty)
        #expect(state.verifyFinished(confirmed: true) == [.query])
    }

    @Test func aRecheckWithoutAKeptPageReadsInFull() {
        var state = watching()
        #expect(state.watch(true, isRecheck: true) == [.query])
    }

    /// The read once more after a new question must wait its pause, also when a timer of an event was still running.
    @Test func theReadOnceMoreRestartsATimerThatIsAlreadyRunning() {
        var state = watching()
        #expect(state.event() == [.schedule])
        _ = state.watch(true)
        _ = state.finished(first)
        #expect(state.rereadOnce() == [.schedule])
    }

    @Test func aRecheckDuringAReadDoesNotDropWhatThatReadFound() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, snapshot: snapshot)
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.watch(true, isRecheck: true)
        #expect(state.finished(first, snapshot: snapshot) == [.query])
        #expect(state.previousPage == snapshot)
    }

    // MARK: Events with a kept page

    @Test func anEventWithAKeptPageChecksTheWayInsteadOfReading() {
        var state = checkable()
        #expect(state.event() == [.schedule])
        #expect(state.event().isEmpty, "bundled into the one check")
        #expect(state.timerFired() == [.verify])
        #expect(state.readCause == .event)
        #expect(state.verifyFinished(confirmed: true).isEmpty)
        #expect(state.pauseMilliseconds > PageWatchState.settleMilliseconds, "events that change nothing slow down")
    }

    @Test func aCheckAfterAnEventThatFailsReadsInFull() {
        var state = checkable()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.verifyFinished(confirmed: false) == [.query])
        #expect(state.finished(second) == [.send(second)])
    }

    /// The window is not the active one under a menu, so the quick check fails there: the way is checked next, not the
    /// whole tree, and later titles go by the way as well.
    @Test func aQuickCheckThatFailsChecksTheWayNext() {
        var state = PageWatchState()
        let kept = AtspiPageSnapshot(
            window: snapshot.window, document: snapshot.document, address: first,
            path: [AtspiPathStep(node: snapshot.window, children: [snapshot.document])]
        )
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, canConfirm: true, snapshot: kept)
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.finished(first, canConfirm: true, snapshot: kept)
        _ = state.nameEvent()
        #expect(state.timerFired() == [.quickCheck])
        #expect(state.quickCheckFinished(confirmed: false) == [.query])
        _ = state.finished(first, snapshot: kept)
        #expect(state.nameEvent() == [.schedule])
        #expect(state.timerFired() == [.verify])
    }

    /// Only a confirmed check needs no read once more: its own follow-up stands for it. A check that fails on a
    /// recheck reads, and that read is followed like every answer.
    @Test func theAnswerOfAFailedRecheckIsReadOnceMoreAndAConfirmedOneIsNot() {
        var failed = checkable()
        _ = failed.watch(true, isRecheck: true)
        _ = failed.verifyFinished(confirmed: false)
        #expect(failed.finished(second) == [.send(second)])
        #expect(failed.sendNeedsReread)
        var confirmed = checkable()
        _ = confirmed.watch(true, isRecheck: true)
        _ = confirmed.verifyFinished(confirmed: true)
        #expect(!confirmed.sendNeedsReread)
    }

    @Test func aTitleDuringACheckOfTheWayIsAQuickCheckOnlyForAPageThatCanBeConfirmed() {
        var state = checkable()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.nameEvent().isEmpty)
        #expect(state.verifyFinished(confirmed: true) == [.schedule])
        #expect(state.timerFired() == [.verify], "no quick check for a page that cannot be confirmed by one")
    }

    @Test func anEventDuringACheckOfTheWayChecksAgainAfterThePause() {
        var state = checkable()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.event().isEmpty)
        #expect(state.verifyFinished(confirmed: true) == [.schedule])
        #expect(state.timerFired() == [.verify])
    }

    /// Without a page that was told and confirmed there is nothing to check by: the event reads in full. That is the
    /// right click before the read once more: the menu read finds none, and the window that becomes active again reads
    /// the page anew.
    @Test func anEventWithoutATellingKeptPageReadsInFull() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first, snapshot: snapshot)
        _ = state.rereadOnce()
        _ = state.timerFired()
        _ = state.finished(nil)
        _ = state.timerFired()
        _ = state.finished(nil)
        #expect(state.event() == [.schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(first, snapshot: snapshot) == [.send(first)])
    }

    // MARK: No read without an end

    /// Without a new question and without an event, a send that fails again and again is retried a few times with a
    /// growing pause and then left until the daemon asks.
    @Test func reportsThatCannotBeSentAreRetriedWithAGrowingPauseAndNotForever() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        var actions = state.finished(first)
        var reads = 1
        var pauses: [Int] = []
        while reads < 100 {
            guard actions.contains(.send(first)) else { break }
            guard state.sendFailed() == [.schedule] else { break }
            pauses.append(state.timerMilliseconds)
            #expect(state.timerFired() == [.query])
            actions = state.finished(first)
            reads += 1
        }
        #expect(reads <= 8, "\(reads) reads")
        #expect(pauses == pauses.sorted() && (pauses.last ?? 0) > PageWatchState.settleMilliseconds)
    }

    @Test func aReportThatWentInStartsTheCountAgain() {
        var state = watching()
        _ = state.sendFailed()
        _ = state.timerFired()
        _ = state.finished(first)
        state.sent()
        #expect(state.sendFailed() == [.schedule])
        #expect(state.timerMilliseconds == 200)
    }

    @Test func theCauseOfEveryReadIsNamed() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true)
        #expect(state.readCause == .newQuestion)
        _ = state.finished(first)
        _ = state.rereadOnce()
        _ = state.timerFired()
        #expect(state.readCause == .reread)
        _ = state.finished(first)
        _ = state.event()
        _ = state.timerFired()
        #expect(state.readCause == .event)
        _ = state.finished(first)
        _ = state.watch(true, isRecheck: true)
        #expect(state.readCause == .recheck)
        _ = state.finished(first)
        _ = state.sendFailed()
        _ = state.timerFired()
        #expect(state.readCause == .sendFailed)
    }

    // MARK: Constant events slow the reads down

    @Test func theSamePageAgainAndAgainLengthensThePauseUpToASecond() {
        var state = watching()
        #expect(state.pauseMilliseconds == PageWatchState.settleMilliseconds)
        var pauses: [Int] = []
        for _ in 0..<8 {
            _ = state.event()
            _ = state.timerFired()
            _ = state.finished(first)
            pauses.append(state.pauseMilliseconds)
        }
        #expect(pauses == [200, 400, 800, 1000, 1000, 1000, 1000, 1000])
        #expect(PageWatchState.maximumSettleMilliseconds == 1000)
    }

    @Test func aChangeOfThePageOrAQuestionStartsTheShortPauseAgain() {
        var state = watching()
        for _ in 0..<4 {
            _ = state.event()
            _ = state.timerFired()
            _ = state.finished(first)
        }
        #expect(state.pauseMilliseconds == PageWatchState.maximumSettleMilliseconds)
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(second) == [.send(second)])
        #expect(state.pauseMilliseconds == PageWatchState.settleMilliseconds)
        for _ in 0..<3 {
            _ = state.event()
            _ = state.timerFired()
            _ = state.finished(second)
        }
        #expect(state.pauseMilliseconds > PageWatchState.settleMilliseconds)
        _ = state.watch(true)
        #expect(state.pauseMilliseconds == PageWatchState.settleMilliseconds)
    }

    // MARK: Events that the registry did not take

    @Test func aRefusedRegistrationDoesNotEndTheConnectionAndThePageIsStillRead() {
        var state = PageWatchState()
        _ = state.watch(true)
        #expect(state.connected(true, eventsComplete: false) == [.query])
        #expect(state.finished(first) == [.send(first)])
    }

    @Test func theNextRequestAsksForTheMissingEventsAgainAndReadsAnyway() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true, eventsComplete: false)
        _ = state.finished(first)
        #expect(state.watch(true) == [.registerMissingEvents, .query])
        #expect(state.finished(first) == [.send(first)])
    }

    @Test func aRequestDuringAReadAsksForTheMissingEventsToo() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true, eventsComplete: false)
        #expect(state.watch(true) == [.registerMissingEvents])
    }

    @Test func onceTheEventsAreCompleteNothingIsAskedAgain() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true, eventsComplete: false)
        _ = state.finished(first)
        state.eventsComplete()
        #expect(state.watch(true) == [.query])
    }

    @Test func withAllEventsNothingIsAskedAgain() {
        var state = watching()
        #expect(state.watch(true) == [.query])
    }

    @Test func aNewConnectionForgetsWhatWasMissing() {
        var state = PageWatchState()
        _ = state.watch(true)
        _ = state.connected(true, eventsComplete: false)
        _ = state.watch(false)
        _ = state.watch(true)
        _ = state.connected(true)
        _ = state.finished(first)
        #expect(state.watch(true) == [.query])
    }
}
