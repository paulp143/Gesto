import CoreGraphics
import Foundation
import GestoCore
import Testing

/// Counts installs and removals of the auxiliary menu tap instead of creating a real event tap.
@MainActor
private final class FakeMenuTapDriver {
    private(set) var installs = 0
    private(set) var removes = 0
    var failsToInstall = false

    var driver: MenuTapDriver {
        MenuTapDriver(
            install: { _, _ in
                self.installs += 1
                return self.failsToInstall ? nil : NSObject()
            },
            remove: { _ in self.removes += 1 }
        )
    }
}

@MainActor
private final class Selections {
    var apps: [LauncherApp] = []
}

/// Lifecycle of the auxiliary tap and the body of its callback, driven through the fake driver.
@MainActor
@Suite("Event tap auxiliary menu tap")
struct MacGestureEventTapMenuTapTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let ringCenter = GesturePoint(x: 100, y: 300, timestamp: 0.08)

    private func makeTap(
        driver: FakeMenuTapDriver,
        presenter: RecordingAppMenuPresenter = RecordingAppMenuPresenter(),
        selections: Selections = Selections()
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            menu: AppMenuTracker(apps: MenuSlots([.up: safari])),
            menuPresenter: presenter,
            opensMenu: { $0 == Gesture(.down) },
            menuTapDriver: driver.driver,
            onMenuSelection: { selections.apps.append($0) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { _ in }
        )
    }

    /// The ↓ stroke that opens the menu, ending at (100, 300).
    private func openMenu(_ tap: MacGestureEventTap) {
        func event(_ phase: PointerEvent.Phase, _ y: Double, _ t: Double) -> PointerEvent {
            PointerEvent(phase, button: .secondary, at: GesturePoint(x: 100, y: y, timestamp: t))
        }
        _ = tap.process(event(.down, 100, 0))
        for index in 1..<10 { _ = tap.process(event(.dragged, 100 + Double(index) * 20, Double(index) * 0.008)) }
        _ = tap.process(event(.up, 300, 0.08))
    }

    private var upIcon: CGPoint {
        let offset = AppMenuRing.standard.iconCenterOffset(for: .up)
        return CGPoint(x: ringCenter.x + offset.dx, y: ringCenter.y + offset.dy)
    }

    private func send(
        _ tap: MacGestureEventTap,
        _ type: CGEventType,
        at location: CGPoint = .zero,
        keyCode: Int64 = 0,
        flags: CGEventFlags = []
    ) -> Bool {
        tap.processMenuTapEvent(type: type, keyCode: keyCode, flags: flags, location: location, timestamp: 0)
    }

    // MARK: - Lifecycle

    @Test func openingInstallsTheTapOnce() {
        let driver = FakeMenuTapDriver()
        let tap = makeTap(driver: driver)
        openMenu(tap)
        #expect(tap.isMenuTapInstalled)
        #expect(driver.installs == 1)
        #expect(driver.removes == 0)
    }

    @Test func theTapStaysWhileAClickIsHeldAndGoesAfterItsUp() {
        let driver = FakeMenuTapDriver()
        let tap = makeTap(driver: driver)
        openMenu(tap)
        _ = tap.menuDecision(for: PointerEvent(.down, button: .primary, at: GesturePoint(x: upIcon.x, y: upIcon.y, timestamp: 0)))
        #expect(tap.isMenuTapInstalled)
        #expect(driver.installs == 1)
        #expect(driver.removes == 0)
        _ = tap.menuDecision(for: PointerEvent(.up, button: .primary, at: GesturePoint(x: upIcon.x, y: upIcon.y, timestamp: 0)))
        #expect(!tap.isMenuTapInstalled)
        #expect(driver.removes == 1)
    }

    @Test func removalInsideTheTapCallbackIsDeferred() async {
        let driver = FakeMenuTapDriver()
        let tap = makeTap(driver: driver)
        openMenu(tap)
        #expect(send(tap, .leftMouseDown, at: upIcon))
        #expect(send(tap, .leftMouseUp, at: upIcon))
        // The tap must not be invalidated from inside its own callback.
        #expect(driver.removes == 0)
        await Task.yield()
        await Task.yield()
        #expect(driver.removes == 1)
        #expect(!tap.isMenuTapInstalled)
    }

    @Test func aReopenBeforeTheDeferredRemovalKeepsTheTap() async {
        let driver = FakeMenuTapDriver()
        let tap = makeTap(driver: driver)
        openMenu(tap)
        _ = send(tap, .leftMouseDown, at: upIcon)
        _ = send(tap, .leftMouseUp, at: upIcon)
        openMenu(tap)
        await Task.yield()
        await Task.yield()
        #expect(tap.isMenuOpen)
        #expect(driver.removes == 0)
        #expect(tap.isMenuTapInstalled)
    }

    @Test func stopRemovesTheTapAndTheMenu() {
        let driver = FakeMenuTapDriver()
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(driver: driver, presenter: presenter)
        openMenu(tap)
        tap.stop()
        #expect(driver.removes == 1)
        #expect(!tap.isMenuTapInstalled)
        #expect(presenter.feedback.last == .hide)
    }

    @Test func recoveryOfTheMainTapRemovesTheAuxiliaryTap() async {
        let driver = FakeMenuTapDriver()
        let tap = makeTap(driver: driver)
        openMenu(tap)
        tap.recoverFromDisabledTap(timedOut: true)
        await Task.yield()
        await Task.yield()
        #expect(driver.removes == 1)
        #expect(!tap.isMenuOpen)
    }

    @Test func recoveryOfTheAuxiliaryTapDropsTheMenuAndRemovesTheTap() async {
        let driver = FakeMenuTapDriver()
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(driver: driver, presenter: presenter)
        openMenu(tap)
        tap.recoverFromDisabledMenuTap(timedOut: false)
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.last == .hide)
        await Task.yield()
        await Task.yield()
        #expect(driver.removes == 1)
        #expect(!tap.isMenuTapInstalled)
    }

    // MARK: - A tap that cannot be created

    @Test func aFailedInstallClosesTheMenuAtOnce() {
        let driver = FakeMenuTapDriver()
        driver.failsToInstall = true
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(driver: driver, presenter: presenter)
        openMenu(tap)
        #expect(!tap.isMenuOpen)
        #expect(!tap.isMenuTapInstalled)
        #expect(presenter.feedback.last == .hide)
    }

    @Test func theNextOpenTriesToInstallAgain() {
        let driver = FakeMenuTapDriver()
        driver.failsToInstall = true
        let tap = makeTap(driver: driver)
        openMenu(tap)
        driver.failsToInstall = false
        openMenu(tap)
        #expect(tap.isMenuOpen)
        #expect(tap.isMenuTapInstalled)
        #expect(driver.installs == 2)
    }

    // MARK: - Callback body

    @Test func aLeftClickOnAnIconSelectsTheAppAndIsSwallowed() {
        let selections = Selections()
        let tap = makeTap(driver: FakeMenuTapDriver(), selections: selections)
        openMenu(tap)
        #expect(send(tap, .leftMouseDown, at: upIcon))
        #expect(selections.apps == [safari])
        #expect(send(tap, .leftMouseUp, at: upIcon))
        #expect(selections.apps == [safari])
    }

    @Test func anotherButtonClosesWithoutSelectionAndIsSwallowed() {
        let selections = Selections()
        let tap = makeTap(driver: FakeMenuTapDriver(), selections: selections)
        openMenu(tap)
        #expect(send(tap, .otherMouseDown, at: upIcon))
        #expect(selections.apps.isEmpty)
        #expect(!tap.isMenuOpen)
        #expect(send(tap, .otherMouseUp, at: upIcon))
    }

    @Test func escapeClosesAndIsSwallowedWithItsUp() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(driver: FakeMenuTapDriver(), presenter: presenter)
        openMenu(tap)
        #expect(send(tap, .keyDown, keyCode: 53))
        #expect(!tap.isMenuOpen)
        #expect(presenter.feedback.last == .hide)
        #expect(send(tap, .keyUp, keyCode: 53))
    }

    @Test func escapeWithCommandPassesThroughAndTheMenuStaysOpen() {
        let tap = makeTap(driver: FakeMenuTapDriver())
        openMenu(tap)
        #expect(!send(tap, .keyDown, keyCode: 53, flags: .maskCommand))
        #expect(tap.isMenuOpen)
    }

    @Test func aCommandReleasedBetweenEscapeDownAndUpStillReleasesTheHold() {
        let tap = makeTap(driver: FakeMenuTapDriver())
        openMenu(tap)
        _ = send(tap, .keyDown, keyCode: 53)
        #expect(send(tap, .keyUp, keyCode: 53, flags: .maskCommand))
    }

    @Test func typingIsNeverSwallowed() {
        let tap = makeTap(driver: FakeMenuTapDriver())
        openMenu(tap)
        #expect(!send(tap, .keyDown, keyCode: 0))
        #expect(!send(tap, .keyUp, keyCode: 0))
        #expect(!send(tap, .keyDown, keyCode: 36))
        #expect(tap.isMenuOpen)
    }

    @Test func mouseEventsWhileClosedAreNotSwallowed() {
        let tap = makeTap(driver: FakeMenuTapDriver())
        #expect(!send(tap, .leftMouseDown, at: upIcon))
        #expect(!send(tap, .leftMouseUp, at: upIcon))
        #expect(!send(tap, .mouseMoved, at: upIcon))
        #expect(!send(tap, .keyDown, keyCode: 53))
    }

    @Test func aMoveHighlightsTheIconUnderThePointerAndIsNeverSwallowed() {
        let presenter = RecordingAppMenuPresenter()
        let tap = makeTap(driver: FakeMenuTapDriver(), presenter: presenter)
        openMenu(tap)
        #expect(!send(tap, .mouseMoved, at: upIcon))
        #expect(presenter.feedback.last == .highlight(.up))
        #expect(tap.isMenuOpen)
    }
}
