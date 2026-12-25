import CoreGraphics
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
    var selections: [LauncherApp] = []
    var menuOpens: [Gesture] = []
}

@MainActor
@Suite("Event tap app menu")
struct MacGestureEventTapMenuTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let mail = LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!
    /// The ring centre the test `menuCenter` returns for the gesture end point (100, 300).
    private let ringCenter = GesturePoint(x: 150, y: 300, timestamp: 0.08)

    /// Safari up, Mail right; everything else is a gap.
    private var apps: MenuSlots<LauncherApp> { MenuSlots([.up: safari, .right: mail]) }

    private func makeTap(
        presenter: RecordingAppMenuPresenter,
        log: DeliveryLog,
        apps: MenuSlots<LauncherApp>? = nil,
        opensMenu: @escaping @MainActor (Gesture) -> Bool = { $0 == Gesture(.down) }
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            menu: AppMenuTracker(apps: apps ?? self.apps),
            menuPresenter: presenter,
            opensMenu: opensMenu,
            // Shifted, so a test fails if the tap passes the raw gesture end point on.
            menuCenter: { GesturePoint(x: $0.x + 50, y: $0.y, timestamp: $0.timestamp) },
            onMenuSelection: { log.selections.append($0) },
            onMenuOpen: { log.menuOpens.append($0) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { log.gestures.append($0) }
        )
    }

    private func openMenu(_ tap: MacGestureEventTap) {
        for event in downStroke() { _ = tap.process(event) }
    }

    /// A left click on the icon of `direction`.
    private func clickIcon(_ tap: MacGestureEventTap, _ direction: MenuDirection, phase: PointerEvent.Phase = .down) -> StrokeDecision {
        let offset = AppMenuRing.standard.iconCenterOffset(for: direction)
        return tap.menuDecision(for: event(phase, ringCenter.x + offset.dx, ringCenter.y + offset.dy, button: .primary))
    }

    // MARK: - Opening

    @Test func theOpeningGestureOpensTheMenuAtTheMenuCentreInsteadOfCallingOnGesture() {
        let presenter = RecordingAppMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        #expect(tap.isMenuOpen)
        #expect(presenter.feedback == [.show(apps, center: ringCenter)])
        #expect(log.gestures.isEmpty)
    }

    @Test func aGestureThatDoesNotOpenTheMenuIsDeliveredAsBefore() {
        let presenter = RecordingAppMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log, opensMenu: { _ in false })
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.isEmpty)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func aProfileBindingOfTheOpeningGestureDeliversItInsteadOfOpening() {
        // The resolver says no: a profile bound ↓ to something else, or the switch is off.
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log, opensMenu: { _ in false })
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func withoutAppsTheMenuNeverOpensAndDeliversNothing() {
        let presenter = RecordingAppMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log, apps: .empty, opensMenu: { _ in true })
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.isEmpty)
        #expect(log.gestures.isEmpty)
    }

    @Test func theMenuTapIsNotInstalledWithoutAStartedTap() {
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: DeliveryLog())
        openMenu(tap)
        #expect(tap.isMenuOpen)
        #expect(!tap.isMenuTapInstalled)
    }

    // MARK: - Usage hook (issue #214)

    @Test func onMenuOpenFiresOnceWhenTheRingOpens() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log)
        openMenu(tap)
        #expect(log.menuOpens == [Gesture(.down)])
    }

    @Test func onMenuOpenDoesNotFireWithoutAnyApp() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log, apps: .empty, opensMenu: { _ in true })
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(log.menuOpens.isEmpty)
    }

    @Test func onMenuOpenDoesNotFireForAnOrdinaryGesture() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log, opensMenu: { _ in false })
        openMenu(tap)
        #expect(log.menuOpens.isEmpty)
        #expect(log.gestures == [Gesture(.down)])
    }

    // MARK: - Clicking

    @Test func clickingAnIconSelectsItsAppOnceAndSwallowsDownAndUp() {
        let presenter = RecordingAppMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        #expect(clickIcon(tap, .up) == .suppress)
        #expect(log.selections == [safari])
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
        #expect(clickIcon(tap, .up, phase: .up) == .suppress)
        #expect(log.selections == [safari])
        #expect(log.gestures.isEmpty)
    }

    @Test func eachIconSelectsItsOwnApp() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log)
        openMenu(tap)
        _ = clickIcon(tap, .right)
        #expect(log.selections == [mail])
    }

    @Test func aClickOutsideTheRingClosesWithoutSelection() {
        let presenter = RecordingAppMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        #expect(tap.menuDecision(for: event(.down, 900, 900, button: .primary)) == .suppress)
        #expect(log.selections.isEmpty)
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
        #expect(tap.menuDecision(for: event(.up, 900, 900, button: .primary)) == .suppress)
    }

    @Test func aClickOnAGapClosesWithoutSelection() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log)
        openMenu(tap)
        #expect(clickIcon(tap, .left) == .suppress)
        #expect(log.selections.isEmpty)
        #expect(!tap.isMenuOpen)
    }

    @Test func aRightClickWhileOpenClosesAndIsSwallowed() {
        let presenter = RecordingAppMenuPresenter()
        let log = DeliveryLog()
        let tap = makeTap(presenter: presenter, log: log)
        openMenu(tap)
        #expect(tap.process(event(.down, ringCenter.x, ringCenter.y - 80)) == .suppress)
        #expect(log.selections.isEmpty)
        #expect(!tap.isMenuOpen)
        #expect(tap.process(event(.up, ringCenter.x, ringCenter.y - 80)) == .suppress)
    }

    @Test func afterTheMenuClosedAGestureStrokeWorksAgain() {
        let log = DeliveryLog()
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: log)
        openMenu(tap)
        _ = clickIcon(tap, .up)
        _ = clickIcon(tap, .up, phase: .up)
        // A left stroke is a normal gesture again.
        _ = tap.process(event(.down, 300, 100))
        _ = tap.process(event(.dragged, 200, 100))
        _ = tap.process(event(.up, 100, 100))
        #expect(log.gestures == [Gesture(.left)])
    }

    // MARK: - Closing

    @Test func escapeClosesTheMenuAndIsSwallowed() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        #expect(tap.processCancelKey(isDown: true))
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
        #expect(tap.processCancelKey(isDown: false))
    }

    @Test func anEscapeUpWithoutItsDownIsNotSwallowed() {
        // ⌘ was held at the down (passed through); the up must reach the app, too.
        let tap = makeTap(presenter: RecordingAppMenuPresenter(), log: DeliveryLog())
        openMenu(tap)
        #expect(!tap.processCancelKey(isDown: false))
        #expect(tap.isMenuOpen)
    }

    @Test func escapeWhileClosedIsNotSwallowed() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        #expect(!tap.processCancelKey(isDown: true))
        #expect(!tap.processCancelKey(isDown: false))
        #expect(presenter.feedback.isEmpty)
    }

    @Test func recoveryMidMenuHidesAndLaterEventsPassThrough() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        _ = clickIcon(tap, .left)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(!tap.isMenuOpen)
        #expect(tap.menuDecision(for: event(.up, 0, 0, button: .primary)) == .passThrough)
    }

    @Test func recoveryWhileOpenHides() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
    }

    @Test func stopWhileTheMenuIsOpenHidesIt() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.stop()
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
    }

    @Test func dismissHidesTheMenu() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.dismissMenu()
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
    }

    @Test func dismissWhileClosedSendsNothing() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        tap.dismissMenu()
        #expect(presenter.feedback.isEmpty)
    }

    // MARK: - Changing the apps

    @Test func changingTheAppsWhileOpenHidesTheMenu() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.setLauncherApps(MenuSlots([.down: mail]))
        #expect(presenter.feedback.last == .hide)
        #expect(!tap.isMenuOpen)
    }

    @Test func newAppsApplyToTheNextOpen() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog(), apps: .empty)
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        tap.setLauncherApps(MenuSlots([.down: mail]))
        openMenu(tap)
        #expect(tap.isMenuOpen)
        #expect(presenter.feedback.last == .show(MenuSlots([.down: mail]), center: ringCenter))
    }

    #if DEBUG
    @Test func whileRecordingTheOpeningGestureNeverOpensTheMenu() {
        let presenter = RecordingAppMenuPresenter()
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

    // MARK: - Hover

    private func iconPoint(_ direction: MenuDirection) -> GesturePoint {
        let offset = AppMenuRing.standard.iconCenterOffset(for: direction)
        return GesturePoint(x: ringCenter.x + offset.dx, y: ringCenter.y + offset.dy, timestamp: 0)
    }

    @Test func hoveringAnIconHighlightsItOnce() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.processHover(at: iconPoint(.up))
        tap.processHover(at: iconPoint(.up))
        #expect(presenter.feedback == [.show(apps, center: ringCenter), .highlight(.up)])
    }

    @Test func movingOffTheIconRemovesTheHighlight() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        tap.processHover(at: iconPoint(.up))
        tap.processHover(at: iconPoint(.left))
        #expect(presenter.feedback.last == .highlight(nil))
    }

    @Test func hoveringWhileClosedSendsNothing() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        tap.processHover(at: iconPoint(.up))
        #expect(presenter.feedback.isEmpty)
    }

    @Test func aMoveIsNeverSwallowedByTheMenuTapCallback() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(presenter: presenter, log: DeliveryLog())
        openMenu(tap)
        let location = CGPoint(x: ringCenter.x, y: ringCenter.y - 80)
        let swallowed = tap.processMenuTapEvent(type: .mouseMoved, keyCode: 0, flags: [], location: location, timestamp: 0)
        #expect(!swallowed)
        #expect(tap.isMenuOpen)
        #expect(presenter.feedback.last == .highlight(.up))
    }
}
