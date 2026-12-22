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

    @Test func anEventDuringAReadMeansTheResultIsReadAgainAfterAPause() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.event().isEmpty)
        #expect(state.event().isEmpty)
        #expect(state.finished(second) == [.schedule])
        #expect(state.timerFired() == [.query])
        #expect(state.finished(second) == [.send(second)])
    }

    @Test func aPageThatDidNotChangeIsNotReportedAgain() {
        var state = watching()
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(first).isEmpty)
        _ = state.event()
        _ = state.timerFired()
        #expect(state.finished(nil) == [.send(nil)])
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
}
