import Testing
@testable import GestoCore

@Suite("SearchMenuTracker")
struct SearchMenuTrackerTests {
    private let origin = GesturePoint(x: 100, y: 100, timestamp: 0)
    /// Centre of row 0 and row 1 of the standard layout, relative to the origin.
    private let row0 = GesturePoint(x: 210, y: 120, timestamp: 0)
    private let row1 = GesturePoint(x: 210, y: 148, timestamp: 0)
    private let outside = GesturePoint(x: 5, y: 5, timestamp: 0)

    private let query = SearchQuery(selection: "swift")!

    private func content() -> SearchMenuContent {
        SearchMenuContent(entries: SearchMenuEntry.defaults, query: query)!
    }

    private func opened() -> SearchMenuTracker {
        var tracker = SearchMenuTracker()
        _ = tracker.open(content(), at: origin)
        return tracker
    }

    private func event(_ phase: PointerEvent.Phase, _ button: PointerButton, at point: GesturePoint) -> PointerEvent {
        PointerEvent(phase, button: button, at: point)
    }

    // MARK: Content

    @Test func contentNilWithoutEnabledEntries() {
        let disabled = SearchMenuEntry.defaults.map { entry -> SearchMenuEntry in
            var copy = entry
            copy.isEnabled = false
            return copy
        }
        #expect(SearchMenuContent(entries: disabled, query: query) == nil)
    }

    @Test func contentKeepsOnlyEnabledEntries() {
        var entries = SearchMenuEntry.defaults
        entries[0].isEnabled = false
        let content = SearchMenuContent(entries: entries, query: query)
        #expect(content?.titles == ["DuckDuckGo", "Wikipedia", "YouTube", "Spotlight", "Finder"])
    }

    // MARK: Open

    @Test func openNonFiniteOriginGivesNone() {
        var tracker = SearchMenuTracker()
        let nan = GesturePoint(x: .nan, y: 0, timestamp: 0)
        #expect(tracker.open(content(), at: nan) == .none)
        #expect(!tracker.isOpen)
    }

    @Test func openShowsTitlesAtOrigin() {
        var tracker = SearchMenuTracker()
        #expect(tracker.open(content(), at: origin) == .show(titles: content().titles, origin: origin))
        #expect(tracker.isOpen)
        #expect(tracker.isEngaged)
    }

    @Test func notOpenIsNotHandled() {
        var tracker = SearchMenuTracker()
        #expect(tracker.handle(event(.down, .primary, at: row0)) == .notHandled)
        #expect(tracker.handleCancelKey(isDown: true) == .notHandled)
    }

    // MARK: Hover

    @Test func hoverReportsOnlyChanges() {
        var tracker = opened()
        #expect(tracker.hover(at: row0) == .highlight(0))
        #expect(tracker.hover(at: row0) == .none)
        #expect(tracker.hover(at: row1) == .highlight(1))
        #expect(tracker.hover(at: outside) == .highlight(nil))
        #expect(tracker.hover(at: outside) == .none)
        #expect(tracker.highlightedRow == nil)
    }

    // MARK: Clicks

    @Test func primaryClickOnRowSelectsAndHides() {
        var tracker = opened()
        let outcome = tracker.handle(event(.down, .primary, at: row1))
        #expect(outcome.disposition == .suppress)
        #expect(outcome.feedback == .hide)
        #expect(outcome.selection == SearchMenuSelection(entry: SearchMenuEntry.defaults[1], query: query))
        #expect(!tracker.isOpen)
    }

    @Test func clickInPaddingHidesWithoutSelection() {
        var tracker = opened()
        let outcome = tracker.handle(event(.down, .primary, at: GesturePoint(x: 101, y: 101, timestamp: 0)))
        #expect(outcome.feedback == .hide)
        #expect(outcome.selection == nil)
        #expect(!tracker.isOpen)
    }

    @Test func clickOutsideHidesWithoutSelection() {
        var tracker = opened()
        let outcome = tracker.handle(event(.down, .primary, at: outside))
        #expect(outcome.disposition == .suppress)
        #expect(outcome.selection == nil)
    }

    @Test func secondaryAndOtherButtonsHideWithoutSelection() {
        for button in [PointerButton.secondary, .other] {
            var tracker = opened()
            let outcome = tracker.handle(event(.down, button, at: row0))
            #expect(outcome.feedback == .hide)
            #expect(outcome.selection == nil)
            #expect(outcome.disposition == .suppress)
        }
    }

    @Test func swallowedPressStaysSwallowedUntilUp() {
        var tracker = opened()
        _ = tracker.handle(event(.down, .secondary, at: row0))
        #expect(tracker.handle(event(.dragged, .secondary, at: row0)).disposition == .suppress)
        #expect(tracker.handle(event(.up, .secondary, at: row0)).disposition == .suppress)
        #expect(tracker.handle(event(.dragged, .secondary, at: row0)) == .notHandled)
        #expect(!tracker.isEngaged)
    }

    @Test func draggingWhileOpenPassesThrough() {
        let tracker = opened()
        var open = tracker
        #expect(open.handle(event(.dragged, .primary, at: row0)).disposition == .passThrough)
    }

    // MARK: Escape

    @Test func escapeHidesAndSwallowsRepeatsUntilUp() {
        var tracker = opened()
        let first = tracker.handleCancelKey(isDown: true)
        #expect(first.feedback == .hide)
        #expect(first.disposition == .suppress)
        #expect(tracker.handleCancelKey(isDown: true) == SearchMenuOutcome(disposition: .suppress))
        #expect(tracker.handleCancelKey(isDown: false).disposition == .suppress)
        #expect(tracker.handleCancelKey(isDown: false) == .notHandled)
        #expect(!tracker.isEngaged)
    }

    // MARK: Dismiss and cancel

    @Test func dismissHidesOnce() {
        var tracker = opened()
        #expect(tracker.dismiss() == .hide)
        #expect(tracker.dismiss() == .none)
        #expect(tracker.hover(at: row0) == .none)
    }

    @Test func cancelDropsEverything() {
        var tracker = opened()
        #expect(tracker.cancel() == .hide)
        #expect(tracker.cancel() == .none)
        #expect(tracker.handle(event(.down, .primary, at: row0)) == .notHandled)
        #expect(!tracker.isEngaged)
    }

    @Test func dismissKeepsHeldPressSwallowed() {
        var tracker = opened()
        _ = tracker.handle(event(.down, .secondary, at: row0))
        _ = tracker.dismiss()
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.up, .secondary, at: row0)).disposition == .suppress)
    }
}
