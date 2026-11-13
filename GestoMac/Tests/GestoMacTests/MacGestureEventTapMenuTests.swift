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

/// Downward stroke from (100, 100) to (100, 300): the gesture that opens the menu.
private func downStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100, 100 + Double(index) * 20, t: Double(index) * 0.008))
    }
    events.append(event(.up, 100, 300, t: 0.08))
    return events
}

/// Collects what the tap delivers, on the main actor.
@MainActor
private final class DeliveryLog {
    var gestures: [Gesture] = []
    var selections: [MenuAction] = []
}

@MainActor
@Suite("Event tap menu")
struct MacGestureEventTapMenuTests {
    private let anchor = GesturePoint(x: 100, y: 300, timestamp: 0.08)

    /// Root: up = submenu "Sub" (up: undo), right = entry volumeUp. Everything else is a gap.
    private var layout: MenuLayout {
        let sub = MenuSubmenu(title: "Sub", entries: MenuSlots([.up: MenuEntry(action: .bound(.builtIn(.undo)), title: nil)]))
        return MenuLayout(root: MenuSlots([
            .up: .submenu(sub),
            .right: .entry(MenuEntry(action: .system(.volumeUp), title: nil)),
        ]))
    }

    private func makeTap(
        presenter: RecordingMenuPresenter,
        log: DeliveryLog,
        opensMenu: @escaping @MainActor (Gesture) -> Bool = { $0 == Gesture(.down) }
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            menu: MenuTracker(layout: layout),
            menuPresenter: presenter,
            opensMenu: opensMenu,
            onMenuSelection: { log.selections.append($0) },
            onGesture: { log.gestures.append($0) }
        )
    }

    private func openMenu(_ tap: MacGestureEventTap) {
        for event in downStroke() { _ = tap.process(event) }
    }

    /// A right-drag of 80 pt to the right from (300, 300): selects the `right` slot.
    private func selectRight(_ tap: MacGestureEventTap) {
        _ = tap.process(event(.down, 300, 300))
        _ = tap.process(event(.dragged, 380, 300))
        _ = tap.process(event(.up, 380, 300))
    }

    // MARK: - Opening

    @Test func theOpeningGestureOpensTheMenuInsteadOfCallingOnGesture() {
        let presenter = RecordingMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        #expect(tap.isMenuOpen)
        #expect(presenter.feedback == [.show(.root(layout.root), anchor: anchor)])
        #expect(log.gestures.isEmpty)
    }

    @Test func aGestureThatDoesNotOpenTheMenuIsDeliveredAsBefore() {
        let presenter = RecordingMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log, opensMenu: { _ in false })
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.isEmpty)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func anEmptyLayoutNeverOpensAndDeliversNothing() {
        let presenter = RecordingMenuPresenter()
        let log = DeliveryLog()
        let tap = MacGestureEventTap(
            menu: MenuTracker(layout: .empty),
            menuPresenter: presenter,
            opensMenu: { _ in true },
            onGesture: { log.gestures.append($0) }
        )
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.isEmpty)
        #expect(log.gestures.isEmpty)
    }

    @Test func aProfileBindingOfTheOpeningGestureDeliversItInsteadOfOpening() {
        // The resolver says no (a profile bound ↓ to something else or the switch is off).
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingMenuPresenter(), log: log, opensMenu: { _ in false })
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func theMenuTapIsNotInstalledWithoutAStartedTap() {
        let tap = makeTap(presenter: RecordingMenuPresenter(), log: DeliveryLog())
        openMenu(tap)
        #expect(tap.isMenuOpen)
        #expect(!tap.isMenuTapInstalled)
    }

    // MARK: - Selecting

    @Test func selectingAnEntryCallsOnMenuSelectionOnceAndCloses() {
        let presenter = RecordingMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        selectRight(tap)
        #expect(log.selections == [.system(.volumeUp)])
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
        #expect(log.gestures.isEmpty)
    }

    @Test func menuEventsAreSwallowed() {
        let tap = makeTap(presenter: RecordingMenuPresenter(), log: DeliveryLog())
        openMenu(tap)
        #expect(tap.process(event(.down, 300, 300)) == .suppress)
        #expect(tap.process(event(.dragged, 380, 300)) == .suppress)
        #expect(tap.process(event(.up, 380, 300)) == .suppress)
    }

    @Test func aSubmenuThenAnEntry() {
        let presenter = RecordingMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        // up: opens the submenu "Sub".
        _ = tap.process(event(.down, 300, 300))
        _ = tap.process(event(.dragged, 300, 220))
        _ = tap.process(event(.up, 300, 220))
        #expect(tap.isMenuOpen)
        #expect(log.selections.isEmpty)
        // up again: undo.
        _ = tap.process(event(.down, 300, 300))
        _ = tap.process(event(.dragged, 300, 220))
        _ = tap.process(event(.up, 300, 220))
        #expect(log.selections == [.bound(.builtIn(.undo))])
        #expect(!tap.isMenuOpen)
    }

    @Test func afterTheMenuClosedAGestureStrokeWorksAgain() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingMenuPresenter(), log: log)
        openMenu(tap)
        selectRight(tap)
        // A left stroke is a normal gesture again.
        _ = tap.process(event(.down, 300, 100))
        _ = tap.process(event(.dragged, 200, 100))
        _ = tap.process(event(.up, 100, 100))
        #expect(log.gestures == [Gesture(.left)])
    }

    // MARK: - Closing

    @Test func escapeClosesTheMenuAndIsSwallowed() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        #expect(tap.processCancelKey(isDown: true))
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
        #expect(tap.processCancelKey(isDown: false))
    }

    @Test func anEscapeUpWithoutItsDownIsNotSwallowed() {
        // ⌘ was held at the down (passed through); the up must reach the app, too.
        let tap = makeTap(presenter: RecordingMenuPresenter(), log: DeliveryLog())
        openMenu(tap)
        #expect(!tap.processCancelKey(isDown: false))
        #expect(tap.isMenuOpen)
    }

    @Test func escapeWhileClosedIsNotSwallowed() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        #expect(!tap.processCancelKey(isDown: true))
        #expect(!tap.processCancelKey(isDown: false))
        #expect(presenter.feedback.isEmpty)
    }

    @Test func aPrimaryClickClosesTheMenuAndBothEventsAreSwallowed() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        #expect(tap.menuDecision(for: event(.down, 50, 50, button: .primary)) == .suppress)
        #expect(presenter.feedback.last == .hide)
        #expect(tap.menuDecision(for: event(.up, 50, 50, button: .primary)) == .suppress)
        #expect(!tap.isMenuOpen)
    }

    @Test func recoveryMidMenuHidesAndLaterEventsPassThrough() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        _ = tap.process(event(.down, 300, 300))
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
        #expect(tap.process(event(.up, 380, 300)) == .passThrough)
    }

    @Test func stopWhileTheMenuIsOpenHidesIt() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.stop()
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
    }

    @Test func dismissHidesTheMenu() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.dismissMenu()
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
    }

    @Test func dismissWhileClosedSendsNothing() {
        let presenter = RecordingMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        tap.dismissMenu()
        #expect(presenter.feedback.isEmpty)
    }

    #if DEBUG
    @Test func whileRecordingTheOpeningGestureNeverOpensTheMenu() {
        let presenter = RecordingMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        tap.startRecording { _, _ in }
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.isEmpty)
        #expect(log.gestures.isEmpty)
        _ = tap.stopRecording()
    }
    #endif
}
