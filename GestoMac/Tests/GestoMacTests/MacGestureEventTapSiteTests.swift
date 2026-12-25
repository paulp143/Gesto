import GestoCore
import Testing

private func event(
    _ phase: PointerEvent.Phase,
    _ x: Double,
    _ y: Double,
    button: PointerButton = .secondary,
    t: Double = 0
) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Right-going secondary-button stroke from (100, 100) to (300, 100): down, drags, up.
private func rightStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100 + Double(index) * 20, 100, t: Double(index) * 0.008))
    }
    events.append(event(.up, 300, 100, t: 0.08))
    return events
}

/// Counts the callbacks the tests check, and what the tap delivers.
@MainActor
private final class SiteLog {
    var triggerPresses = 0
    var strokesWithoutGesture = 0
    var gestures: [Gesture] = []
}

@MainActor
@Suite("Event tap blocked apps and sites")
struct MacGestureEventTapSiteTests {
    /// Blocks `example.com` (issue #111).
    private let blockedSite = GestureBlockState(sitesToCheck: ["example.com"])

    private func makeTap(
        log: SiteLog,
        source: FakeActiveSiteSource?,
        state: GestureBlockState = .unblocked,
        menu: AppMenuTracker = AppMenuTracker(),
        opensMenu: @escaping @MainActor (Gesture) -> Bool = { _ in false }
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            menu: menu,
            opensMenu: opensMenu,
            siteSource: source,
            blockState: state,
            isGestureDialogFrontmost: { _ in false },
            onTriggerPress: { log.triggerPresses += 1 },
            onStrokeWithoutGesture: { log.strokesWithoutGesture += 1 },
            onGesture: { log.gestures.append($0) }
        )
    }

    @discardableResult
    private func feed(_ events: [PointerEvent], into tap: MacGestureEventTap) -> StrokeDecision {
        var last: StrokeDecision = .passThrough
        for event in events { last = tap.process(event) }
        return last
    }

    @Test("without a source the stroke delivers its gesture as before")
    func noSourceDeliversAsBefore() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: nil)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test("a blocked site passes the whole stroke through")
    func blockedSitePassesWholeStrokeThrough() {
        let log = SiteLog()
        let feedback = RecordingFeedbackPresenter()
        let tap = MacGestureEventTap(
            feedback: feedback,
            siteSource: FakeActiveSiteSource(host: "example.com"),
            blockState: blockedSite,
            isGestureDialogFrontmost: { _ in false },
            onGesture: { log.gestures.append($0) }
        )
        for event in rightStroke() {
            #expect(tap.process(event) == .passThrough)
        }
        #expect(log.gestures.isEmpty)
        #expect(feedback.received.isEmpty)
    }

    @Test("a blocked plain click is passed through, not replayed")
    func blockedSiteClickIsNotReplayed() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: "example.com"), state: blockedSite)
        #expect(tap.process(event(.down, 100, 100)) == .passThrough)
        #expect(tap.process(event(.up, 100, 100, t: 0.05)) == .passThrough)
    }

    @Test("a blocked press still calls onTriggerPress once")
    func blockedSiteStillCallsTriggerPress() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: "example.com"), state: blockedSite)
        feed(rightStroke(), into: tap)
        #expect(log.triggerPresses == 1)
    }

    @Test("a blocked press reports a stroke without gesture exactly once")
    func blockedPressReportsStrokeWithoutGestureOnce() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: "example.com"), state: blockedSite)
        feed(rightStroke(), into: tap)
        #expect(log.strokesWithoutGesture == 1)
    }

    @Test("an allowed host delivers and is read once")
    func allowedHostDeliversAndReadsOnce() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "other.com")
        let tap = makeTap(log: log, source: source, state: blockedSite)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
        #expect(source.readCount == 1)
    }

    @Test("an unknown host delivers")
    func unknownHostDelivers() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: nil), state: blockedSite)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test("unblocked state never reads the source")
    func emptySitesNeverRead() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com")
        let tap = makeTap(log: log, source: source, state: .unblocked)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
        #expect(source.readCount == 0)
    }

    @Test("a disabled app passes through without a read")
    func disabledAppPassesThroughWithoutRead() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com")
        let state = GestureBlockState(isFrontmostAppDisabled: true, sitesToCheck: ["example.com"])
        let tap = makeTap(log: log, source: source, state: state)
        #expect(tap.process(event(.down, 100, 100)) == .passThrough)
        #expect(source.readCount == 0)
    }

    @Test("a disabled app without a source passes through")
    func disabledAppWithoutSource() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: nil, state: GestureBlockState(isFrontmostAppDisabled: true))
        #expect(tap.process(event(.down, 100, 100)) == .passThrough)
    }

    @Test("a capture is never gated")
    func captureIsNeverGated() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com")
        let tap = makeTap(log: log, source: source, state: blockedSite)
        var captured: GestureCapture?
        tap.beginCapture { captured = $0 }
        #expect(tap.process(event(.down, 100, 100)) == .suppress)
        feed(Array(rightStroke().dropFirst()), into: tap)
        #expect(captured != nil)
        #expect(source.readCount == 0)
    }

    @Test("a stale visible stroke is discarded when a blocked press arrives")
    func staleVisibleStrokeIsDiscarded() {
        let log = SiteLog()
        let feedback = RecordingFeedbackPresenter()
        let tap = MacGestureEventTap(
            feedback: feedback,
            siteSource: FakeActiveSiteSource(host: "example.com"),
            isGestureDialogFrontmost: { _ in false },
            onGesture: { log.gestures.append($0) }
        )
        // Down and two drags, the up is lost.
        feed([event(.down, 100, 100), event(.dragged, 150, 100), event(.dragged, 200, 100)], into: tap)
        tap.blockState = blockedSite
        #expect(tap.process(event(.down, 500, 500)) == .passThrough)
        #expect(feedback.received.last == .end(.discarded))
        #expect(tap.process(event(.dragged, 600, 500)) == .passThrough)
        #expect(tap.process(event(.up, 700, 500, t: 0.08)) == .passThrough)
        #expect(log.gestures.isEmpty)
    }

    @Test("a stale stroke inside the click radius shows no feedback")
    func staleClickStrokeShowsNoFeedback() {
        let log = SiteLog()
        let feedback = RecordingFeedbackPresenter()
        let tap = MacGestureEventTap(
            feedback: feedback,
            siteSource: FakeActiveSiteSource(host: "example.com"),
            blockState: .unblocked,
            isGestureDialogFrontmost: { _ in false },
            onGesture: { log.gestures.append($0) }
        )
        feed([event(.down, 100, 100)], into: tap)
        let before = feedback.received.count
        tap.blockState = blockedSite
        #expect(tap.process(event(.down, 500, 500)) == .passThrough)
        #expect(feedback.received.count == before)
    }

    @Test("a state change applies on the next press")
    func stateChangeAppliesOnNextPress() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: "example.com"))
        feed(rightStroke(), into: tap)
        tap.blockState = blockedSite
        feed(rightStroke(), into: tap)
        tap.blockState = .unblocked
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right), Gesture(.right)])
    }

    @Test("a state change mid-stroke does not interrupt the stroke")
    func stateChangeMidStrokeDoesNotInterrupt() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: "example.com"))
        feed([event(.down, 100, 100), event(.dragged, 150, 100)], into: tap)
        tap.blockState = blockedSite
        feed([event(.dragged, 200, 100), event(.dragged, 250, 100), event(.up, 300, 100, t: 0.08)], into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test("other buttons never read the source")
    func otherButtonsNeverRead() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com")
        let tap = makeTap(log: log, source: source, state: blockedSite)
        _ = tap.process(event(.down, 100, 100, button: .primary))
        _ = tap.process(event(.down, 100, 100, button: .other(3)))
        #expect(source.readCount == 0)
    }

    @Test("an open menu handles the down first, so no read happens")
    func openMenuSeesDownFirst() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com")
        let apps = MenuSlots([.up: LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!])
        let tap = makeTap(
            log: log,
            source: source,
            state: .unblocked,
            menu: AppMenuTracker(apps: apps),
            opensMenu: { $0 == Gesture(.down) }
        )
        // Opens the menu with a downward stroke while nothing is blocked; the block comes afterwards.
        var opening = [event(.down, 100, 100)]
        for index in 1..<10 {
            opening.append(event(.dragged, 100, 100 + Double(index) * 20, t: Double(index) * 0.008))
        }
        opening.append(event(.up, 100, 300, t: 0.08))
        feed(opening, into: tap)
        #expect(tap.isMenuOpen)
        tap.blockState = blockedSite
        #expect(tap.process(event(.down, 500, 500)) == .suppress)
        #expect(source.readCount == 0)
    }

    #if DEBUG
    @Test("a blocked stroke is not recorded")
    func recordingIgnoresBlockedStroke() {
        let log = SiteLog()
        let tap = makeTap(log: log, source: FakeActiveSiteSource(host: "example.com"), state: blockedSite)
        tap.startRecording { _, _ in }
        feed(rightStroke(), into: tap)
        #expect(tap.stopRecording().isEmpty)
    }
    #endif
}

@MainActor
@Suite("Event tap blocked links")
struct MacGestureEventTapLinkTests {
    private let watchLink = BlockedSite(host: "youtube.com", path: "/watch")!

    private func state(links: [BlockedSite] = [], sites: Set<String> = []) -> GestureBlockState {
        GestureBlockState(sitesToCheck: sites, linksToCheck: BlockedLinks(links))
    }

    private func makeTap(log: SiteLog, source: FakeActiveSiteSource?, state: GestureBlockState) -> MacGestureEventTap {
        MacGestureEventTap(
            siteSource: source,
            blockState: state,
            isGestureDialogFrontmost: { _ in false },
            onTriggerPress: { log.triggerPresses += 1 },
            onStrokeWithoutGesture: { log.strokesWithoutGesture += 1 },
            onGesture: { log.gestures.append($0) }
        )
    }

    private func feed(_ events: [PointerEvent], into tap: MacGestureEventTap) {
        for event in events { _ = tap.process(event) }
    }

    @Test("a blocked link passes the whole stroke through")
    func blockedLinkPassesWholeStrokeThrough() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "www.youtube.com", path: "/watch/abc")
        let tap = makeTap(log: log, source: source, state: state(links: [watchLink]))
        for event in rightStroke() {
            #expect(tap.process(event) == .passThrough)
        }
        #expect(log.gestures.isEmpty)
    }

    @Test("another path on the same host delivers its gesture")
    func otherPathDelivers() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "youtube.com", path: "/feed")
        let tap = makeTap(log: log, source: source, state: state(links: [watchLink]))
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test("a subdomain of a link host and a page without a path deliver")
    func subdomainAndUnknownPathDeliver() {
        for source in [FakeActiveSiteSource(host: "music.youtube.com", path: "/watch"), FakeActiveSiteSource(host: "youtube.com", path: nil)] {
            let log = SiteLog()
            let tap = makeTap(log: log, source: source, state: state(links: [watchLink]))
            feed(rightStroke(), into: tap)
            #expect(log.gestures == [Gesture(.right)])
        }
    }

    @Test("with links only, a press reads the page once and never the host")
    func linksOnlyReadsPageOnce() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "youtube.com", path: "/watch")
        let tap = makeTap(log: log, source: source, state: state(links: [watchLink]))
        feed(rightStroke(), into: tap)
        #expect(source.pageReadCount == 1)
        #expect(source.readCount == 0)
    }

    @Test("with domains only, a press reads the host once and never the path")
    func domainsOnlyNeverReadsPath() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com", path: "/a")
        let tap = makeTap(log: log, source: source, state: state(sites: ["other.com"]))
        feed(rightStroke(), into: tap)
        #expect(source.readCount == 1)
        #expect(source.pageReadCount == 0)
    }

    @Test("with domains and links, one page read decides both")
    func domainsAndLinksReadPageOnce() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "example.com", path: "/a")
        let tap = makeTap(log: log, source: source, state: state(links: [watchLink], sites: ["example.com"]))
        for event in rightStroke() {
            #expect(tap.process(event) == .passThrough)
        }
        #expect(source.pageReadCount == 1)
        #expect(source.readCount == 0)
    }

    @Test("an empty state reads nothing")
    func emptyStateReadsNothing() {
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "youtube.com", path: "/watch")
        let tap = makeTap(log: log, source: source, state: .unblocked)
        feed(rightStroke(), into: tap)
        #expect(source.readCount == 0)
        #expect(source.pageReadCount == 0)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test("paused entries never block and never cause a read")
    func pausedEntriesDoNothing() throws {
        let settings = GestoSettings(blockedSites: [
            BlockedSiteEntry(site: watchLink, isPaused: true),
            BlockedSiteEntry(site: try #require(BlockedSite(host: "example.com")), isPaused: true),
        ])
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "youtube.com", path: "/watch")
        let state = settings.gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        let tap = makeTap(log: log, source: source, state: state)
        feed(rightStroke(), into: tap)
        #expect(source.readCount == 0)
        #expect(source.pageReadCount == 0)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test("an active link from the settings blocks and a state change applies on the next press")
    func settingsLinkBlocksAndStateChangeApplies() throws {
        var settings = GestoSettings()
        settings.addSite(watchLink)
        let log = SiteLog()
        let source = FakeActiveSiteSource(host: "youtube.com", path: "/watch/x")
        let tap = makeTap(log: log, source: source, state: settings.gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true))
        feed(rightStroke(), into: tap)
        #expect(log.gestures.isEmpty)

        settings.setSitePaused(watchLink, true)
        tap.blockState = settings.gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }
}
