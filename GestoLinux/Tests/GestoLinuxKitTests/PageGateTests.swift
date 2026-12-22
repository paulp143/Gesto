import GestoCore
import Testing
@testable import GestoLinuxKit

/// Which page in front blocks the gestures (issue #336): when the daemon asks the agent for the page, and what a
/// report of it means. Pure, so every case is tested without an agent or a browser.
@Suite("Page gate")
struct PageGateTests {
    private static let brave = "brave-browser"

    private static func settings(
        enabled: Bool = true, sites: [BlockedSiteEntry] = [BlockedSiteEntry(site: BlockedSite(host: "blocked.example")!)]
    ) -> GestoSettings {
        GestoSettings(blockedSites: sites, linuxSiteBlockingEnabled: enabled)
    }

    /// A gate with the settings applied and a browser in front, the watch running.
    private static func watching(_ settings: GestoSettings = settings()) -> PageGate {
        var gate = PageGate()
        _ = gate.configure(settings)
        _ = gate.focusChanged(app: brave)
        return gate
    }

    private static func page(_ host: String, _ path: String? = "") -> ActivePage {
        ActivePage(host: host, path: path)
    }

    // MARK: When the agent is asked

    @Test func nothingIsAskedWithoutTheSwitch() {
        var gate = PageGate()
        #expect(gate.configure(Self.settings(enabled: false)).isEmpty)
        #expect(gate.focusChanged(app: Self.brave).isEmpty)
        #expect(!gate.wantsWatch)
    }

    @Test func nothingIsAskedWithoutAnActiveEntry() {
        var gate = PageGate()
        #expect(gate.configure(Self.settings(sites: [])).isEmpty)
        #expect(gate.focusChanged(app: Self.brave).isEmpty)
        let paused = [BlockedSiteEntry(site: BlockedSite(host: "blocked.example")!, isPaused: true)]
        #expect(gate.configure(Self.settings(sites: paused)).isEmpty)
        #expect(!gate.wantsWatch)
    }

    @Test func nothingIsAskedWithoutABrowserInFront() {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        #expect(gate.focusChanged(app: "org.gnome.Nautilus").isEmpty)
        #expect(gate.focusChanged(app: nil).isEmpty)
        #expect(!gate.wantsWatch)
    }

    @Test func aBrowserInFrontStartsTheWatchAndEveryChangeOfFocusAsksAgain() {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        #expect(gate.focusChanged(app: Self.brave) == [.watch(true)])
        // A new window of the same browser: a fresh report.
        #expect(gate.focusChanged(app: Self.brave) == [.watch(true)])
        #expect(gate.focusChanged(app: "google-chrome") == [.watch(true)])
    }

    @Test func leavingTheBrowserEndsTheWatch() {
        var gate = Self.watching()
        #expect(gate.focusChanged(app: "org.gnome.Nautilus") == [.watch(false)])
        #expect(gate.focusChanged(app: "firefox").isEmpty)
        #expect(gate.focusChanged(app: Self.brave) == [.watch(true)])
    }

    @Test func switchingOffEndsTheWatchAndTheBlock() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.isBlocked)
        #expect(gate.configure(Self.settings(enabled: false)) == [.blocked(false), .watch(false)])
        #expect(!gate.isBlocked)
    }

    @Test func emptyingTheListEndsTheWatchAndTheBlock() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.configure(Self.settings(sites: [])) == [.blocked(false), .watch(false)])
    }

    @Test func switchingOnWithABrowserInFrontAsksAtOnce() {
        var gate = PageGate()
        _ = gate.configure(Self.settings(enabled: false))
        _ = gate.focusChanged(app: Self.brave)
        #expect(gate.configure(Self.settings()) == [.watch(true)])
    }

    @Test func aSettingsChangeThatIsOfNoConcernDoesNothing() {
        var gate = Self.watching()
        #expect(gate.configure(Self.settings()).isEmpty)
        var changed = Self.settings()
        changed.gesturesEnabled = false
        #expect(gate.configure(changed).isEmpty)
    }

    @Test func aNewListIsReadAgainAndEvaluatedAtOnce() {
        var gate = Self.watching(Self.settings(sites: [BlockedSiteEntry(site: BlockedSite(host: "other.example")!)]))
        _ = gate.page(Self.page("blocked.example"))
        #expect(!gate.isBlocked)
        let actions = gate.configure(Self.settings())
        #expect(actions == [.blocked(true), .watch(true)])
    }

    // MARK: What a report means

    @Test func anUnknownPageIsAllowed() {
        var gate = Self.watching()
        #expect(gate.page(nil).isEmpty)
        #expect(gate.page(Self.page("fine.example")).isEmpty)
        #expect(!gate.isBlocked)
    }

    @Test func aDomainAndItsSubdomainsAreBlocked() {
        var gate = Self.watching()
        #expect(gate.page(Self.page("blocked.example", "/docs/a")) == [.blocked(true)])
        #expect(gate.page(Self.page("www.blocked.example")).isEmpty)
        #expect(gate.isBlocked)
        #expect(gate.page(Self.page("notblocked.example")) == [.blocked(false)])
    }

    @Test func aLinkBlocksItsPathAndTheOnesBelow() {
        let link = BlockedSiteEntry(site: BlockedSite(host: "video.example", path: "/watch")!)
        var gate = Self.watching(Self.settings(sites: [link]))
        #expect(gate.page(Self.page("video.example", "/watch/123")) == [.blocked(true)])
        #expect(gate.page(Self.page("video.example", "/home")) == [.blocked(false)])
        #expect(gate.page(Self.page("video.example", "")).isEmpty)
        // A page whose path is not known is allowed.
        #expect(gate.page(Self.page("video.example", nil)).isEmpty)
    }

    @Test func aPausedEntryBlocksNothing() {
        let paused = BlockedSiteEntry(site: BlockedSite(host: "paused.example")!, isPaused: true)
        let active = BlockedSiteEntry(site: BlockedSite(host: "blocked.example")!)
        var gate = Self.watching(Self.settings(sites: [paused, active]))
        #expect(gate.page(Self.page("paused.example")).isEmpty)
        #expect(!gate.isBlocked)
    }

    @Test func aReportWithoutTheWatchIsIgnored() {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        #expect(gate.page(Self.page("blocked.example")).isEmpty)
        #expect(!gate.isBlocked)
        _ = gate.focusChanged(app: "org.gnome.Nautilus")
        #expect(gate.page(Self.page("blocked.example")).isEmpty)
    }

    // MARK: Back to allowed

    @Test func everyChangeOfFocusAllowsFirst() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.focusChanged(app: Self.brave) == [.blocked(false), .watch(true)])
        #expect(!gate.isBlocked)
        // Then the fresh report decides.
        #expect(gate.page(Self.page("blocked.example")) == [.blocked(true)])
    }

    @Test func leavingTheBrowserAllowsAndEndsTheWatch() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.focusChanged(app: "org.gnome.Nautilus") == [.blocked(false), .watch(false)])
    }

    @Test func noPageAfterTheLossOfTheAgentsConnectionAllowsAndDoesNotAskAgain() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.page(nil) == [.blocked(false)])
        #expect(gate.page(nil).isEmpty)
        // Asked again with the next change of focus.
        #expect(gate.focusChanged(app: Self.brave) == [.watch(true)])
    }

    @Test func aRestartedAgentIsAskedAgainAndTheBlockIsDropped() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.agentRestarted() == [.blocked(false), .watch(true)])
        #expect(!gate.isBlocked)
    }

    @Test func aRestartedAgentIsNotAskedWithoutAReason() {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        #expect(gate.agentRestarted().isEmpty)
        _ = gate.focusChanged(app: "org.gnome.Nautilus")
        #expect(gate.agentRestarted().isEmpty)
    }

    @Test func theLostAgentLeavesNothingBlocked() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.agentGone() == [.blocked(false)])
        #expect(gate.agentGone().isEmpty)
        // Asked once an agent is there again.
        #expect(gate.agentRestarted() == [.watch(true)])
    }

    // MARK: Pause

    /// A pause ends the watch, but the verdict stays: after the resume the page is still blocked until the fresh
    /// report says otherwise.
    @Test func aPauseEndsTheWatchAndKeepsTheBlock() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        #expect(gate.running(false) == [.watch(false)])
        #expect(gate.isBlocked)
        #expect(gate.running(false).isEmpty)
        #expect(gate.running(true) == [.watch(true)])
        #expect(gate.isBlocked)
        #expect(gate.page(Self.page("fine.example")) == [.blocked(false)])
    }

    @Test func nothingIsAskedWhilePaused() {
        var gate = PageGate()
        _ = gate.running(false)
        #expect(gate.configure(Self.settings()).isEmpty)
        #expect(gate.focusChanged(app: Self.brave).isEmpty)
        #expect(gate.page(Self.page("blocked.example")).isEmpty)
        #expect(!gate.isBlocked)
        #expect(gate.running(true) == [.watch(true)])
    }

    @Test func aNewWindowDuringAPauseAllowsAndAsksAfterTheResume() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        _ = gate.running(false)
        #expect(gate.focusChanged(app: Self.brave) == [.blocked(false)])
        #expect(gate.running(true) == [.watch(true)])
    }

    @Test func aResumeWithoutAReasonAsksNothing() {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        _ = gate.running(false)
        #expect(gate.running(true).isEmpty)
    }

    // MARK: A press that was let through

    @Test func aPressOnABlockedPageAsksAgain() {
        var gate = Self.watching()
        _ = gate.page(Self.page("blocked.example"))
        // Not a new question: the window in front did not change.
        #expect(gate.recheck() == [.recheck])
        // The answer says the page is another one now (a web app that changed its path without an event).
        #expect(gate.page(Self.page("blocked.example", "/other")).isEmpty)
        #expect(gate.page(Self.page("fine.example")) == [.blocked(false)])
    }

    @Test func aPressOnAPageThatIsNotBlockedAsksNothing() {
        var gate = Self.watching()
        #expect(gate.recheck().isEmpty)
        _ = gate.page(Self.page("blocked.example"))
        _ = gate.page(nil)
        #expect(gate.recheck().isEmpty)
    }

    @Test func aPressWithoutTheWatchAsksNothing() {
        var gate = PageGate()
        #expect(gate.recheck().isEmpty)
    }

    // MARK: Chromium browsers

    @Test(arguments: ["brave-browser", "Brave-browser", "google-chrome", "chromium", "microsoft-edge", "vivaldi-stable", "opera"])
    func everyChromiumBrowserIsWatched(_ identifier: String) {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        #expect(gate.focusChanged(app: identifier) == [.watch(true)])
    }

    @Test(arguments: ["firefox", "org.gnome.Nautilus", "Code", ""])
    func otherAppsAreNot(_ identifier: String) {
        var gate = PageGate()
        _ = gate.configure(Self.settings())
        #expect(gate.focusChanged(app: identifier).isEmpty)
    }
}
