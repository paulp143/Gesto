import CoreGraphics
import Foundation
import GestoCore
import Testing

/// Counts installs and removals of the auxiliary menu tap instead of creating a real event tap.
@MainActor
private final class FakeSearchMenuTapDriver {
    private(set) var installs = 0
    private(set) var removes = 0

    var driver: MenuTapDriver {
        MenuTapDriver(
            install: { _ in
                self.installs += 1
                return NSObject()
            },
            remove: { _ in self.removes += 1 }
        )
    }
}

@MainActor
private final class RecordingSearchPresenter: SearchMenuPresenter {
    private(set) var feedbacks: [SearchMenuFeedback] = []

    func present(_ feedback: SearchMenuFeedback) {
        feedbacks.append(feedback)
    }
}

/// Everything the tap reported, in order.
@MainActor
private final class SearchMenuEvents {
    private(set) var requests: [(gesture: Gesture, point: GesturePoint)] = []
    private(set) var opened: [Gesture] = []
    private(set) var selections: [SearchMenuSelection] = []
    private(set) var gestures: [Gesture] = []

    func request(_ gesture: Gesture, _ point: GesturePoint) {
        requests.append((gesture, point))
    }

    func didOpen(_ gesture: Gesture) {
        opened.append(gesture)
    }

    func selected(_ selection: SearchMenuSelection) {
        selections.append(selection)
    }

    func gesture(_ gesture: Gesture) {
        gestures.append(gesture)
    }
}

/// Lifecycle and routing of the search menu through the event tap (issue #229).
@MainActor
@Suite("Event tap search menu")
struct MacGestureEventTapSearchMenuTests {
    private let downRight = Gesture(.down, .right)
    private let origin = GesturePoint(x: 100, y: 100, timestamp: 0)
    /// Centre of row 0 and row 1 of the standard layout, for a block at `origin`.
    private let row0 = GesturePoint(x: 210, y: 120, timestamp: 0)
    private let row1 = GesturePoint(x: 210, y: 148, timestamp: 0)
    private let query = SearchQuery(selection: "swift")!

    private func makeTap(
        driver: FakeSearchMenuTapDriver,
        presenter: RecordingSearchPresenter,
        events: SearchMenuEvents
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            menuTapDriver: driver.driver,
            searchMenuPresenter: presenter,
            opensSearchMenu: { $0 == Gesture(.down, .right) },
            onSearchMenuRequest: { events.request($0, $1) },
            onSearchMenuOpen: { events.didOpen($0) },
            onSearchMenuSelection: { events.selected($0) },
            onGesture: { events.gesture($0) }
        )
    }

    private func content() -> SearchMenuContent {
        SearchMenuContent(entries: SearchMenuEntry.defaults, query: query)!
    }

    /// Draws ↓→ with the secondary button and ends it at (280, 300).
    private func drawDownRight(_ tap: MacGestureEventTap) {
        func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, _ t: Double) -> PointerEvent {
            PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
        }
        _ = tap.process(event(.down, 100, 100, 0))
        for index in 1..<10 { _ = tap.process(event(.dragged, 100, 100 + Double(index) * 20, Double(index) * 0.008)) }
        for index in 1..<10 { _ = tap.process(event(.dragged, 100 + Double(index) * 20, 300, 0.08 + Double(index) * 0.008)) }
        _ = tap.process(event(.up, 280, 300, 0.2))
    }

    /// Opens the search menu at `origin` through the public API, as the AppDelegate does after the read.
    private func open(_ tap: MacGestureEventTap) {
        tap.openSearchMenu(content(), at: origin, gesture: downRight)
    }

    private func event(_ phase: PointerEvent.Phase, _ button: PointerButton, at point: GesturePoint) -> PointerEvent {
        PointerEvent(phase, button: button, at: point)
    }

    // MARK: Request

    @Test func downRightRequestsTheMenuInsteadOfDelivering() {
        let driver = FakeSearchMenuTapDriver()
        let events = SearchMenuEvents()
        let tap = makeTap(driver: driver, presenter: RecordingSearchPresenter(), events: events)
        drawDownRight(tap)
        #expect(events.requests.count == 1)
        #expect(events.requests.first?.gesture == downRight)
        #expect(events.requests.first?.point == GesturePoint(x: 280, y: 300, timestamp: 0.2))
        #expect(events.gestures.isEmpty)
        #expect(!tap.isSearchMenuOpen)
    }

    // MARK: Open

    @Test func openShowsTheMenuInstallsTheTapAndReportsTheGesture() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let events = SearchMenuEvents()
        let tap = makeTap(driver: driver, presenter: presenter, events: events)
        open(tap)
        #expect(tap.isSearchMenuOpen)
        #expect(tap.isMenuOpen)
        #expect(presenter.feedbacks.first == .show(titles: content().titles, origin: origin))
        #expect(events.opened == [downRight])
        #expect(driver.installs == 1)
    }

    @Test func openIsIgnoredDuringAStroke() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let events = SearchMenuEvents()
        let tap = makeTap(driver: driver, presenter: presenter, events: events)
        _ = tap.process(event(.down, .secondary, at: origin))
        open(tap)
        #expect(!tap.isSearchMenuOpen)
        #expect(presenter.feedbacks.isEmpty)
        #expect(events.opened.isEmpty)
    }

    @Test func openIsIgnoredWhileTheAppMenuIsEngaged() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let events = SearchMenuEvents()
        let tap = MacGestureEventTap(
            menu: AppMenuTracker(apps: MenuSlots([.up: LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!])),
            opensMenu: { $0 == Gesture(.down) },
            menuTapDriver: driver.driver,
            searchMenuPresenter: presenter,
            onSearchMenuOpen: { events.didOpen($0) },
            onGesture: { _ in }
        )
        // Opens the app menu with a plain ↓ stroke.
        _ = tap.process(event(.down, .secondary, at: origin))
        for index in 1..<10 { _ = tap.process(event(.dragged, .secondary, at: GesturePoint(x: 100, y: 100 + Double(index) * 20, timestamp: Double(index) * 0.008))) }
        _ = tap.process(event(.up, .secondary, at: GesturePoint(x: 100, y: 300, timestamp: 0.08)))
        open(tap)
        #expect(!tap.isSearchMenuOpen)
        #expect(events.opened.isEmpty)
    }

    // MARK: Routing while open

    @Test func hoverHighlightsTheRowUnderThePointer() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let tap = makeTap(driver: driver, presenter: presenter, events: SearchMenuEvents())
        open(tap)
        tap.processHover(at: row1)
        #expect(presenter.feedbacks.last == .highlight(1))
    }

    @Test func leftClickOnARowReportsTheSelectionAfterHiding() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let events = SearchMenuEvents()
        let tap = makeTap(driver: driver, presenter: presenter, events: events)
        open(tap)
        let down = tap.menuDecision(for: event(.down, .primary, at: row1))
        #expect(down == .suppress)
        #expect(events.selections == [SearchMenuSelection(entry: SearchMenuEntry.defaults[1], query: query)])
        #expect(presenter.feedbacks.last == .hide)
        #expect(!tap.isSearchMenuOpen)
        // The swallowed press keeps the tap until its release, then the tap is removed.
        #expect(driver.removes == 0)
        _ = tap.menuDecision(for: event(.up, .primary, at: row1))
        #expect(driver.removes == 1)
    }

    @Test func escapeClosesTheMenu() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let tap = makeTap(driver: driver, presenter: presenter, events: SearchMenuEvents())
        open(tap)
        #expect(tap.processCancelKey(isDown: true))
        #expect(presenter.feedbacks.last == .hide)
        #expect(!tap.isSearchMenuOpen)
    }

    @Test func rightPressWhileOpenIsSwallowedUntilUp() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let tap = makeTap(driver: driver, presenter: presenter, events: SearchMenuEvents())
        open(tap)
        #expect(tap.menuDecision(for: event(.down, .secondary, at: row0)) == .suppress)
        #expect(presenter.feedbacks.last == .hide)
        #expect(tap.menuDecision(for: event(.up, .secondary, at: row0)) == .suppress)
    }

    // MARK: Closing paths

    @Test func dismissMenuClosesTheSearchMenu() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let tap = makeTap(driver: driver, presenter: presenter, events: SearchMenuEvents())
        open(tap)
        tap.dismissMenu()
        #expect(!tap.isSearchMenuOpen)
        #expect(presenter.feedbacks.last == .hide)
    }

    @Test func stopCancelsTheSearchMenu() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let tap = makeTap(driver: driver, presenter: presenter, events: SearchMenuEvents())
        open(tap)
        tap.stop()
        #expect(!tap.isSearchMenuOpen)
        #expect(presenter.feedbacks.last == .hide)
    }

    @Test func disabledMenuTapCancelsTheSearchMenu() {
        let driver = FakeSearchMenuTapDriver()
        let presenter = RecordingSearchPresenter()
        let tap = makeTap(driver: driver, presenter: presenter, events: SearchMenuEvents())
        open(tap)
        tap.recoverFromDisabledMenuTap(timedOut: true)
        #expect(!tap.isSearchMenuOpen)
        #expect(presenter.feedbacks.last == .hide)
    }
}
