import Testing
@testable import GestoCore

@Suite("AppMenuTracker")
struct AppMenuTrackerTests {
    private let center = GesturePoint(x: 500, y: 500, timestamp: 0)
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let mail = LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!

    /// Safari up, Mail right; everything else is a gap.
    private var apps: MenuSlots<LauncherApp> { MenuSlots([.up: safari, .right: mail]) }

    private func openTracker() -> AppMenuTracker {
        var tracker = AppMenuTracker(apps: apps)
        _ = tracker.open(at: center)
        return tracker
    }

    private func event(_ phase: PointerEvent.Phase, _ button: PointerButton = .primary, dx: Double = 0, dy: Double = 0) -> PointerEvent {
        PointerEvent(phase, button: button, at: GesturePoint(x: center.x + dx, y: center.y + dy, timestamp: 0))
    }

    private var suppress: AppMenuOutcome { AppMenuOutcome(disposition: .suppress) }
    private var upIcon: (dx: Double, dy: Double) { AppMenuRing.standard.iconCenterOffset(for: .up) }
    private var rightIcon: (dx: Double, dy: Double) { AppMenuRing.standard.iconCenterOffset(for: .right) }

    // MARK: - Opening

    @Test func openWithoutAppsStaysClosed() {
        var tracker = AppMenuTracker()
        #expect(tracker.open(at: center) == .none)
        #expect(!tracker.isOpen)
        #expect(!tracker.isEngaged)
    }

    @Test func openWithANonFiniteCentreStaysClosed() {
        var tracker = AppMenuTracker(apps: apps)
        #expect(tracker.open(at: GesturePoint(x: .nan, y: 0, timestamp: 0)) == .none)
        #expect(tracker.open(at: GesturePoint(x: 0, y: .infinity, timestamp: 0)) == .none)
        #expect(!tracker.isOpen)
    }

    @Test func openShowsTheAppsAtTheCentre() {
        var tracker = AppMenuTracker(apps: apps)
        #expect(tracker.open(at: center) == .show(apps, center: center))
        #expect(tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.center == center)
    }

    @Test func aClosedTrackerIgnoresEvents() {
        var tracker = AppMenuTracker(apps: apps)
        for phase in [PointerEvent.Phase.down, .dragged, .up] {
            #expect(tracker.handle(event(phase)) == .notHandled)
        }
        #expect(tracker.handleCancelKey(isDown: true) == .notHandled)
    }

    // MARK: - Clicking

    @Test func aPrimaryClickOnAnOccupiedSlotSelectsItAndSwallowsDownAndUp() {
        var tracker = openTracker()
        let down = tracker.handle(event(.down, dx: upIcon.dx, dy: upIcon.dy))
        #expect(down == AppMenuOutcome(disposition: .suppress, feedback: .hide, selection: safari))
        #expect(!tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.up, dx: upIcon.dx, dy: upIcon.dy)) == suppress)
        #expect(!tracker.isEngaged)
    }

    @Test func eachOccupiedSlotSelectsItsOwnApp() {
        var tracker = openTracker()
        #expect(tracker.handle(event(.down, dx: rightIcon.dx, dy: rightIcon.dy)).selection == mail)
    }

    @Test func aClickOnAGapClosesWithoutSelection() {
        var tracker = openTracker()
        let left = AppMenuRing.standard.iconCenterOffset(for: .left)
        #expect(tracker.handle(event(.down, dx: left.dx, dy: left.dy)) == AppMenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isOpen)
        #expect(tracker.handle(event(.up, dx: left.dx, dy: left.dy)) == suppress)
    }

    @Test func aClickInTheDeadZoneOrOutsideClosesWithoutSelection() {
        for (dx, dy) in [(0.0, 0.0), (0, 5), (400, 400), (0, -(AppMenuRing.standard.outerRadius + 5))] {
            var tracker = openTracker()
            #expect(tracker.handle(event(.down, dx: dx, dy: dy)) == AppMenuOutcome(disposition: .suppress, feedback: .hide), "\(dx),\(dy)")
            _ = tracker.handle(event(.up, dx: dx, dy: dy))
            #expect(!tracker.isEngaged)
        }
    }

    @Test(arguments: [PointerButton.secondary, .other(3)])
    func anotherButtonClosesAndSwallowsTheWholeClickEvenOnAnIcon(button: PointerButton) {
        var tracker = openTracker()
        let down = tracker.handle(event(.down, button, dx: upIcon.dx, dy: upIcon.dy))
        #expect(down == AppMenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(down.selection == nil)
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.dragged, button, dx: 5, dy: 5)) == suppress)
        #expect(tracker.handle(event(.up, button)) == suppress)
        #expect(!tracker.isEngaged)
    }

    @Test(arguments: [PointerButton.primary, .secondary, .other(3)])
    func anUpWithoutItsDownPassesThroughWhileOpen(button: PointerButton) {
        var tracker = openTracker()
        #expect(tracker.handle(event(.up, button)) == AppMenuOutcome(disposition: .passThrough))
        #expect(tracker.handle(event(.dragged, button)) == AppMenuOutcome(disposition: .passThrough))
        #expect(tracker.isOpen)
    }

    @Test func aStaleHoldEndsOnTheNextDownWhileClosed() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down)) // closes; the up is lost
        #expect(tracker.isEngaged)
        #expect(tracker.handle(event(.down)) == .notHandled)
        #expect(!tracker.isEngaged)
    }

    // MARK: - Cancel key

    @Test func escapeClosesAndSwallowsDownRepeatAndUp() {
        var tracker = openTracker()
        #expect(tracker.handleCancelKey(isDown: true) == AppMenuOutcome(disposition: .suppress, feedback: .hide))
        #expect(!tracker.isOpen)
        #expect(tracker.isEngaged)
        #expect(tracker.handleCancelKey(isDown: true) == suppress)
        #expect(tracker.handleCancelKey(isDown: false) == suppress)
        #expect(!tracker.isEngaged)
        #expect(tracker.handleCancelKey(isDown: false) == .notHandled)
    }

    @Test func aLostEscapeUpDoesNotBlockTheNextOpen() {
        var tracker = openTracker()
        _ = tracker.handleCancelKey(isDown: true)
        _ = tracker.open(at: center)
        #expect(tracker.handleCancelKey(isDown: true) == AppMenuOutcome(disposition: .suppress, feedback: .hide))
    }

    @Test func anEscapeUpWithoutItsDownIsNotHandled() {
        var tracker = openTracker()
        #expect(tracker.handleCancelKey(isDown: false) == .notHandled)
        #expect(tracker.isOpen)
    }

    // MARK: - setApps, dismiss, cancel

    @Test func setAppsWhileOpenHidesAndKeepsHolds() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .secondary)) // closes, holds the right button
        _ = tracker.open(at: center)
        #expect(tracker.setApps(MenuSlots([.down: mail])) == .hide)
        #expect(!tracker.isOpen)
        #expect(tracker.handle(event(.up, .secondary)) == suppress)
        #expect(tracker.apps[.down] == mail)
    }

    @Test func setAppsWhileClosedChangesNothingVisible() {
        var tracker = AppMenuTracker()
        #expect(tracker.setApps(apps) == .none)
        #expect(tracker.apps == apps)
    }

    @Test func settingNoAppsMakesTheNextOpenFail() {
        var tracker = openTracker()
        _ = tracker.setApps(.empty)
        #expect(tracker.open(at: center) == .none)
    }

    @Test func dismissKeepsTheHoldAndCancelDropsEverything() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, .other(3)))
        _ = tracker.open(at: center)
        #expect(tracker.dismiss() == .hide)
        #expect(tracker.isEngaged)
        #expect(tracker.cancel() == .none)
        #expect(!tracker.isEngaged)
        #expect(tracker.handle(event(.up, .other(3))) == .notHandled)
    }

    @Test func cancelWhileOpenHides() {
        var tracker = openTracker()
        #expect(tracker.cancel() == .hide)
        #expect(!tracker.isEngaged)
    }

    @Test func cancelAlsoDropsAHeldCancelKey() {
        var tracker = openTracker()
        _ = tracker.handleCancelKey(isDown: true)
        _ = tracker.cancel()
        #expect(tracker.handleCancelKey(isDown: false) == .notHandled)
    }

    @Test func reopeningAfterASelectionWorks() {
        var tracker = openTracker()
        _ = tracker.handle(event(.down, dx: upIcon.dx, dy: upIcon.dy))
        _ = tracker.handle(event(.up, dx: upIcon.dx, dy: upIcon.dy))
        #expect(tracker.open(at: center) == .show(apps, center: center))
    }
}

@Suite("AppMenuTracker hover")
struct AppMenuTrackerHoverTests {
    private let center = GesturePoint(x: 500, y: 500, timestamp: 0)
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let mail = LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!

    private func openTracker() -> AppMenuTracker {
        var tracker = AppMenuTracker(apps: MenuSlots([.up: safari, .right: mail]))
        _ = tracker.open(at: center)
        return tracker
    }

    private func point(_ direction: MenuDirection) -> GesturePoint {
        let offset = AppMenuRing.standard.iconCenterOffset(for: direction)
        return GesturePoint(x: center.x + offset.dx, y: center.y + offset.dy, timestamp: 0)
    }

    @Test func hoveringAnOccupiedIconHighlightsIt() {
        var tracker = openTracker()
        #expect(tracker.hover(at: point(.up)) == .highlight(.up))
        #expect(tracker.highlightedDirection == .up)
    }

    @Test func hoveringTheSameIconAgainReportsNothing() {
        var tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        #expect(tracker.hover(at: point(.up)) == .none)
    }

    @Test func movingToAnotherIconSwitchesTheHighlight() {
        var tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        #expect(tracker.hover(at: point(.right)) == .highlight(.right))
    }

    @Test func emptySlotsDeadZoneAndOutsideHighlightNothing() {
        var tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        #expect(tracker.hover(at: point(.left)) == .highlight(nil))
        #expect(tracker.hover(at: point(.up)) == .highlight(.up))
        #expect(tracker.hover(at: center) == .highlight(nil))
        #expect(tracker.hover(at: GesturePoint(x: 5000, y: 5000, timestamp: 0)) == .none)
    }

    @Test func hoveringWhileClosedDoesNothing() {
        var tracker = AppMenuTracker(apps: MenuSlots([.up: safari]))
        #expect(tracker.hover(at: point(.up)) == .none)
        #expect(tracker.highlightedDirection == nil)
    }

    @Test func closingAndReopeningClearsTheHighlight() {
        var tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        _ = tracker.dismiss()
        #expect(tracker.highlightedDirection == nil)
        _ = tracker.open(at: center)
        #expect(tracker.highlightedDirection == nil)
        // The first hover after reopening reports again.
        #expect(tracker.hover(at: point(.up)) == .highlight(.up))
    }

    @Test func aClickClearsTheHighlight() {
        var tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        _ = tracker.handle(PointerEvent(.down, button: .primary, at: point(.up)))
        #expect(tracker.highlightedDirection == nil)
    }

    @Test func escapeAndCancelClearTheHighlight() {
        var tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        _ = tracker.handleCancelKey(isDown: true)
        #expect(tracker.highlightedDirection == nil)
        tracker = openTracker()
        _ = tracker.hover(at: point(.up))
        _ = tracker.cancel()
        #expect(tracker.highlightedDirection == nil)
    }
}
