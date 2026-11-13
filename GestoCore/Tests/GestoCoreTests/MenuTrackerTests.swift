import Testing
@testable import GestoCore

@Suite("MenuTracker")
struct MenuTrackerTests {
    private let anchor = GesturePoint(x: 500, y: 500, timestamp: 0)
    private let undo = MenuEntry(action: .bound(.builtIn(.undo)), title: "Undo")
    private let volumeUp = MenuEntry(action: .system(.volumeUp), title: nil)
    private let redo = MenuEntry(action: .bound(.builtIn(.redo)), title: nil)

    /// Root: up = submenu "Sub" (up: undo, right: volumeUp), right = entry volumeUp, downLeft = entry redo.
    /// Everything else is a gap.
    private var layout: MenuLayout {
        let sub = MenuSubmenu(title: "Sub", entries: MenuSlots([.up: undo, .right: volumeUp]))
        return MenuLayout(root: MenuSlots([
            .up: .submenu(sub),
            .right: .entry(volumeUp),
            .downLeft: .entry(redo),
        ]))
    }

    private func openTracker() -> MenuTracker {
        var tracker = MenuTracker(layout: layout)
        _ = tracker.open(at: anchor)
        return tracker
    }

    private func point(_ x: Double, _ y: Double) -> GesturePoint { GesturePoint(x: x, y: y, timestamp: 0) }

    private func event(_ phase: PointerEvent.Phase, _ button: PointerButton = .secondary, _ x: Double = 100, _ y: Double = 100) -> PointerEvent {
        PointerEvent(phase, button: button, at: point(x, y))
    }

    private var suppress: MenuOutcome { MenuOutcome(disposition: .suppress) }

    // MARK: - Opening

    @Test func openOnAnEmptyLayoutStaysClosed() {
        var tracker = MenuTracker(layout: .empty)
        #expect(tracker.open(at: anchor) == .none)
        #expect(!tracker.isOpen)
        #expect(!tracker.isEngaged)
    }

    @Test func openWithANonFiniteAnchorStaysClosed() {
        var tracker = MenuTracker(layout: layout)
        #expect(tracker.open(at: point(.nan, 0)) == .none)
        #expect(tracker.open(at: point(0, .infinity)) == .none)
        #expect(!tracker.isOpen)
    }

    @Test func openShowsTheRootAtTheAnchor() {
        var tracker = MenuTracker(layout: layout)
        #expect(tracker.open(at: anchor) == .show(.root(layout.root), anchor: anchor))
        #expect(tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.currentScreen == .root(layout.root))
        #expect(tracker.highlightedDirection == nil)
    }

    @Test func closedTrackerIgnoresEvents() {
        var tracker = MenuTracker(layout: layout)
        #expect(tracker.handle(event(.down)) == .notHandled)
        #expect(tracker.handle(event(.dragged)) == .notHandled)
        #expect(tracker.handle(event(.up)) == .notHandled)
        #expect(tracker.handleCancelKey(isDown: true) == .notHandled)
        #expect(tracker.currentScreen == nil)
    }

    // MARK: - Highlight

    @Test func dragHighlightsByDirectionFromTheDownPoint() {
        var tracker = openTracker()
        #expect(tracker.handle(event(.down, .secondary, 100, 100)) == suppress)
        // Under 20 pt: nothing yet.
        #expect(tracker.handle(event(.dragged, .secondary, 100, 90)) == suppress)
        // Past 20 pt upward: up.
        #expect(tracker.handle(event(.dragged, .secondary, 100, 70)) == MenuOutcome(disposition: .suppress, feedback: .highlight(.up)))
        // Same direction again: no feedback.
        #expect(tracker.handle(event(.dragged, .secondary, 100, 60)) == suppress)
        #expect(tracker.highlightedDirection == .up)
        // Turn to upRight.
        #expect(tracker.handle(event(.dragged, .secondary, 160, 40)) == MenuOutcome(disposition: .suppress, feedback: .highlight(.upRight)))
        // Back inside the radius.
        #expect(tracker.handle(event(.dragged, .secondary, 105, 100)) == MenuOutcome(disposition: .suppress, feedback: .highlight(nil)))
        #expect(tracker.highlightedDirection == nil)
    }

    @Test func theOriginIsTheDownPointNotTheAnchor() {
        var tracker = openTracker() // anchor (500, 500)
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        // From the anchor this would be down-left; from the down point it is right.
        let outcome = tracker.handle(event(.dragged, .secondary, 160, 100))
        #expect(outcome.feedback == .highlight(.right))
    }

    @Test func hysteresisKeepsTheHighlightInsideTheBand() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        #expect(tracker.handle(event(.dragged, .secondary, 200, 100)).feedback == .highlight(.right))
        // 25° above the horizontal: inside the 22.5° ± 5° band, previous right is kept.
        #expect(tracker.handle(event(.dragged, .secondary, 200, 100 - 100 * 0.4663)) == suppress)
        #expect(tracker.highlightedDirection == .right)
    }

    @Test func aNonFiniteDragPointChangesNothing() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        #expect(tracker.handle(event(.dragged, .secondary, .nan, 100)) == suppress)
        #expect(tracker.highlightedDirection == .right)
    }

    @Test func aSecondDownMidDragRestartsTheSelection() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        // The up was lost: another down starts over and clears the highlight.
        #expect(tracker.handle(event(.down, .secondary, 300, 300)) == MenuOutcome(disposition: .suppress, feedback: .highlight(nil)))
        #expect(tracker.highlightedDirection == nil)
        #expect(tracker.handle(event(.dragged, .secondary, 300, 380)).feedback == .highlight(.down))
    }

    @Test func aNonFiniteDownPointGivesNoOrigin() {
        var tracker = openTracker()
        #expect(tracker.handle(event(.down, .secondary, .nan, 0)) == suppress)
        #expect(tracker.handle(event(.dragged, .secondary, 100, 100)) == suppress)
        #expect(tracker.highlightedDirection == nil)
    }

    // MARK: - Release

    @Test func releaseOnAnEntryFiresItAndCloses() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        let outcome = tracker.handle(event(.up, .secondary, 200, 100))
        #expect(outcome == MenuOutcome(disposition: .suppress, feedback: .hide, selection: .system(.volumeUp)))
        #expect(!tracker.isOpen)
        #expect(!tracker.isEngaged)
    }

    @Test func releaseOnASubmenuShowsItAndStaysOpen() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 100, 30))
        let outcome = tracker.handle(event(.up, .secondary, 100, 30))
        guard case .submenu(let submenu)? = layout.root[.up] else {
            Issue.record("root up must be a submenu")
            return
        }
        #expect(outcome == MenuOutcome(disposition: .suppress, feedback: .show(.submenu(submenu), anchor: anchor)))
        #expect(tracker.isOpen)
        #expect(tracker.currentScreen == .submenu(submenu))
        #expect(tracker.highlightedDirection == nil)
    }

    @Test func aSecondDragSelectsInsideTheSubmenu() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 100, 30))
        _ = tracker.handle(event(.up, .secondary, 100, 30))
        _ = tracker.handle(event(.down, .secondary, 300, 300))
        _ = tracker.handle(event(.dragged, .secondary, 380, 300))
        let outcome = tracker.handle(event(.up, .secondary, 380, 300))
        #expect(outcome == MenuOutcome(disposition: .suppress, feedback: .hide, selection: .system(.volumeUp)))
        #expect(!tracker.isOpen)
    }

    @Test func releaseOnAGapInTheSubmenuKeepsTheMenuOpen() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 100, 30))
        _ = tracker.handle(event(.up, .secondary, 100, 30))
        _ = tracker.handle(event(.down, .secondary, 300, 300))
        _ = tracker.handle(event(.dragged, .secondary, 300, 380)) // down: a gap in the submenu
        let outcome = tracker.handle(event(.up, .secondary, 300, 380))
        #expect(outcome == MenuOutcome(disposition: .suppress, feedback: .highlight(nil)))
        #expect(tracker.isOpen)
    }

    @Test func releaseOnAGapOnTheRootKeepsTheMenuOpen() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        // left is a gap on the root page.
        #expect(tracker.handle(event(.up, .secondary, 20, 100)) == suppress)
        #expect(tracker.isOpen)
    }

    @Test func releaseBelowTheMinimumClosesWithoutSelection() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        // Return to the down point and release: nothing selected, the menu closes.
        let outcome = tracker.handle(event(.up, .secondary, 105, 100))
        #expect(outcome == MenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isOpen)
    }

    @Test func aPlainRightClickClosesTheMenu() {
        var tracker = openTracker()
        #expect(tracker.handle(event(.down, .secondary, 100, 100)) == suppress)
        #expect(tracker.handle(event(.up, .secondary, 100, 100)) == MenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isEngaged)
    }

    @Test func hysteresisAppliesToTheRelease() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100)) // right
        // Release inside the band above right: right is kept.
        let outcome = tracker.handle(event(.up, .secondary, 200, 100 - 100 * 0.4663))
        #expect(outcome.selection == .system(.volumeUp))
    }

    // MARK: - Cancel key

    @Test func escapeClosesAndSwallowsDownRepeatAndUp() {
        var tracker = openTracker()
        #expect(tracker.handleCancelKey(isDown: true) == MenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.handleCancelKey(isDown: true) == suppress) // auto-repeat
        #expect(tracker.handleCancelKey(isDown: false) == suppress)
        #expect(!tracker.isEngaged)
        #expect(tracker.handleCancelKey(isDown: false) == .notHandled)
    }

    @Test func escapeMidDragClosesAndSwallowsTheRestOfTheDrag() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        #expect(tracker.handleCancelKey(isDown: true).feedback == .hide)
        _ = tracker.handleCancelKey(isDown: false)
        #expect(tracker.handle(event(.dragged, .secondary, 250, 100)) == suppress)
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.up, .secondary, 250, 100)) == suppress)
        #expect(!tracker.isEngaged)
        // The next right-drag is a normal gesture stroke again.
        #expect(tracker.handle(event(.down)) == .notHandled)
    }

    @Test func aLostEscapeUpDoesNotBlockTheNextOpen() {
        var tracker = openTracker()
        _ = tracker.handleCancelKey(isDown: true) // closes; the up never arrives
        #expect(tracker.isEngaged)
        _ = tracker.open(at: anchor)
        // Escape closes the reopened menu again instead of being swallowed as an auto-repeat.
        #expect(tracker.handleCancelKey(isDown: true) == MenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isOpen)
    }

    @Test func escapeInASubmenuClosesTheWholeMenu() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 100, 30))
        _ = tracker.handle(event(.up, .secondary, 100, 30)) // submenu
        #expect(tracker.currentScreen != .root(layout.root))
        #expect(tracker.handleCancelKey(isDown: true).feedback == .hide)
        #expect(tracker.currentScreen == nil)
        _ = tracker.handleCancelKey(isDown: false)
        #expect(!tracker.isEngaged)
    }

    // MARK: - Interleaved input

    @Test func openingMidDragRestartsCleanly() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        _ = tracker.open(at: anchor)
        #expect(tracker.highlightedDirection == nil)
        #expect(tracker.currentScreen == .root(layout.root))
        // The pending drag has no origin any more; its up does not select anything.
        #expect(tracker.handle(event(.up, .secondary, 200, 100)).selection == nil)
    }

    @Test func aPrimaryClickMidSelectionDragClosesAndTheDragStaysSwallowed() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 200, 100))
        #expect(tracker.handle(event(.down, .primary)).feedback == .hide)
        #expect(!tracker.isOpen)
        #expect(tracker.handle(event(.up, .secondary, 200, 100)).selection == nil)
        #expect(tracker.handle(event(.up, .primary)) == suppress)
        #expect(!tracker.isEngaged)
    }

    @Test func dismissThenReopenWhileADragIsStillHeld() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.dismiss()
        _ = tracker.open(at: anchor)
        #expect(tracker.isOpen)
        #expect(tracker.handle(event(.up, .secondary, 100, 100)).selection == nil)
    }

    // MARK: - Other buttons

    @Test(arguments: [PointerButton.primary, .other])
    func anotherButtonClosesAndSwallowsTheWholeClick(button: PointerButton) {
        var tracker = openTracker()
        #expect(tracker.handle(event(.down, button)) == MenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.dragged, button, 120, 100)) == suppress)
        #expect(tracker.handle(event(.up, button)) == suppress)
        #expect(!tracker.isEngaged)
    }

    @Test(arguments: [PointerButton.primary, .other])
    func anUpWithoutItsDownPassesThroughWhileOpen(button: PointerButton) {
        var tracker = openTracker()
        #expect(tracker.handle(event(.up, button)) == MenuOutcome(disposition: .passThrough))
        #expect(tracker.isOpen)
    }

    // MARK: - dismiss and cancel

    @Test func cancelMidDragHidesAndForgetsEverything() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        #expect(tracker.cancel() == .hide)
        #expect(!tracker.isEngaged)
        #expect(tracker.handle(event(.up, .secondary, 100, 100)) == .notHandled)
    }

    @Test func cancelWhileClosedChangesNothing() {
        var tracker = MenuTracker(layout: layout)
        #expect(tracker.cancel() == .none)
        #expect(tracker.dismiss() == .none)
    }

    @Test func dismissMidDragHidesButKeepsSwallowingTheDrag() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        #expect(tracker.dismiss() == .hide)
        #expect(!tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.up, .secondary, 100, 100)) == suppress)
        #expect(!tracker.isEngaged)
    }

    @Test func cancelAlsoDropsAHeldCancelKey() {
        var tracker = openTracker()
        _ = tracker.handleCancelKey(isDown: true)
        _ = tracker.cancel()
        #expect(!tracker.isEngaged)
        #expect(tracker.handleCancelKey(isDown: false) == .notHandled)
    }

    @Test func reopeningStartsAtTheRoot() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary, 100, 100))
        _ = tracker.handle(event(.dragged, .secondary, 100, 30))
        _ = tracker.handle(event(.up, .secondary, 100, 30)) // submenu
        #expect(tracker.open(at: anchor) == .show(.root(layout.root), anchor: anchor))
        #expect(tracker.currentScreen == .root(layout.root))
    }
}
