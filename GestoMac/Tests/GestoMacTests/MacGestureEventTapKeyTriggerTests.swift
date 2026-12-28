import CoreGraphics
import GestoCore
import Testing

/// Counts installs, enables and removals of the stroke tap instead of creating a real event tap.
@MainActor
private final class FakeStrokeTapDriver {
    private(set) var installs = 0
    private(set) var enables: [Bool] = []
    private(set) var removes = 0

    var driver: StrokeTapDriver {
        StrokeTapDriver(
            install: { _, _ in
                self.installs += 1
                return NSObject()
            },
            setEnabled: { _, enabled in self.enables.append(enabled) },
            remove: { _ in self.removes += 1 }
        )
    }
}

@MainActor
private final class KeyTriggerLog {
    var gestures: [Gesture] = []
    var captures: [GestureCapture] = []
    var presses = 0
    var strokesWithoutGesture = 0
}

private let f13KeyCode: Int64 = 105
private let f13Trigger = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!)

/// `index` 0 is the start; every event is 8 ms apart.
private func time(_ index: Int) -> CGEventTimestamp {
    CGEventTimestamp(index) * 8_000_000
}

/// Starts a stroke that recognizes ↓ (the same shape as the pointer tests): key down, nine moves, key up.
@MainActor
private func runDownStroke(_ tap: MacGestureEventTap, keyCode: Int64 = f13KeyCode) -> [MacGestureEventTap.KeyEventOutcome] {
    var outcomes = [tap.processKeyEvent(
        type: .keyDown, keyCode: keyCode, flags: [], isRepeat: false, location: CGPoint(x: 100, y: 100), timestamp: time(0)
    )]
    for index in 1..<10 {
        tap.processStrokeTapEvent(
            type: .mouseMoved, location: CGPoint(x: 100, y: 100 + Double(index) * 20), timestamp: time(index)
        )
    }
    outcomes.append(tap.processKeyEvent(
        type: .keyUp, keyCode: keyCode, flags: [], isRepeat: false, location: CGPoint(x: 100, y: 300), timestamp: time(10)
    ))
    return outcomes
}

@MainActor
@Suite("Event tap key triggers")
struct MacGestureEventTapKeyTriggerTests {
    private func makeTap(
        _ trigger: GestureTrigger,
        driver: FakeStrokeTapDriver,
        log: KeyTriggerLog,
        blockState: GestureBlockState = .unblocked
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            trigger: trigger,
            strokeTapDriver: driver.driver,
            blockState: blockState,
            isGestureDialogFrontmost: { _ in false },
            onTriggerPress: { log.presses += 1 },
            onStrokeWithoutGesture: { log.strokesWithoutGesture += 1 },
            onGesture: { log.gestures.append($0) }
        )
    }

    @Test func keyDownSwallowsAndEnablesStrokeTap() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        let outcome = tap.processKeyEvent(
            type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0)
        )
        #expect(outcome.drop)
        #expect(driver.installs == 1)
        #expect(driver.enables.last == true)
        #expect(tap.isStrokeTapEnabled)
    }

    @Test func movesDrawAndDeliverOnKeyUp() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        let outcomes = runDownStroke(tap)
        #expect(outcomes.allSatisfy { $0.drop })
        #expect(log.gestures == [Gesture(.down)])
        #expect(outcomes.allSatisfy { $0.replayPoint == nil })
    }

    @Test func repeatsAreSwallowed() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        _ = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0))
        let repeated = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: true, location: .zero, timestamp: time(1))
        #expect(repeated.drop)
        #expect(log.presses == 1)
    }

    @Test func tapWithoutMoveRequestsReplay() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        let point = CGPoint(x: 40, y: 50)
        _ = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: point, timestamp: time(0))
        let up = tap.processKeyEvent(type: .keyUp, keyCode: f13KeyCode, flags: [], isRepeat: false, location: point, timestamp: time(1))
        #expect(up.drop)
        #expect(up.replayPoint == GesturePoint(x: 40, y: 50, timestamp: 0))
        #expect(log.gestures.isEmpty)
    }

    @Test func clickCancelsAndDisablesStrokeTap() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        _ = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0))
        tap.processStrokeTapEvent(type: .leftMouseDown, location: CGPoint(x: 5, y: 5), timestamp: time(1))
        #expect(driver.enables.last == false)
        #expect(!tap.isStrokeTapEnabled)
        let up = tap.processKeyEvent(type: .keyUp, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(2))
        #expect(up.drop)
        #expect(up.replayPoint == nil)
        #expect(log.gestures.isEmpty)
    }

    @Test func modifierEventsAreNeverSwallowed() throws {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(try #require(GestureTrigger(holding: [.control])), driver: driver, log: log)
        let press = tap.processKeyEvent(type: .flagsChanged, keyCode: 0, flags: [.maskControl], isRepeat: false, location: .zero, timestamp: time(0))
        #expect(!press.drop)
        let other = tap.processKeyEvent(type: .flagsChanged, keyCode: 0, flags: [], isRepeat: false, location: .zero, timestamp: time(1))
        #expect(!other.drop)
    }

    @Test func modifierTriggerDeliversOnLastRelease() throws {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(try #require(GestureTrigger(holding: [.control])), driver: driver, log: log)
        _ = tap.processKeyEvent(type: .flagsChanged, keyCode: 0, flags: [.maskControl], isRepeat: false, location: CGPoint(x: 100, y: 100), timestamp: time(0))
        for index in 1..<10 {
            tap.processStrokeTapEvent(type: .mouseMoved, location: CGPoint(x: 100, y: 100 + Double(index) * 20), timestamp: time(index))
        }
        let release = tap.processKeyEvent(type: .flagsChanged, keyCode: 0, flags: [], isRepeat: false, location: CGPoint(x: 100, y: 300), timestamp: time(10))
        #expect(!release.drop)
        #expect(release.replayPoint == nil)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test func blockedAppPassesKeyTriggerThrough() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log, blockState: GestureBlockState(isFrontmostAppDisabled: true))
        let outcome = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0))
        #expect(!outcome.drop)
        #expect(driver.installs == 0)
        #expect(log.presses == 0)
    }

    @Test func captureTakesKeyStroke() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        tap.beginCapture { log.captures.append($0) }
        _ = runDownStroke(tap)
        #expect(log.captures == [.gesture(Gesture(.down))])
        #expect(log.gestures.isEmpty)
    }

    @Test func onTriggerPressFiresOnKeyBegin() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        _ = runDownStroke(tap)
        #expect(log.presses == 1)
    }

    @Test func stopRemovesStrokeTap() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        _ = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0))
        tap.stop()
        #expect(driver.removes == 1)
    }

    @Test func pointerTriggerInstallsNoStrokeTap() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(.secondaryButtonDrag, driver: driver, log: log)
        let outcome = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0))
        #expect(!outcome.drop)
        #expect(driver.installs == 0)
    }

    @Test func recoverFromDisabledStrokeTapCancels() {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(f13Trigger, driver: driver, log: log)
        _ = tap.processKeyEvent(type: .keyDown, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(0))
        tap.recoverFromDisabledStrokeTap(timedOut: true)
        #expect(driver.enables.last == false)
        let up = tap.processKeyEvent(type: .keyUp, keyCode: f13KeyCode, flags: [], isRepeat: false, location: .zero, timestamp: time(1))
        #expect(up.drop)
        #expect(log.gestures.isEmpty)
    }

    @Test func anotherKeyCancelsAModifierStroke() throws {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(try #require(GestureTrigger(holding: [.control, .option])), driver: driver, log: log)
        _ = tap.processKeyEvent(
            type: .flagsChanged, keyCode: 0, flags: [.maskControl, .maskAlternate], isRepeat: false,
            location: CGPoint(x: 100, y: 100), timestamp: time(0)
        )
        #expect(tap.isStrokeTapEnabled)
        for index in 1..<5 {
            tap.processStrokeTapEvent(type: .mouseMoved, location: CGPoint(x: 100, y: 100 + Double(index) * 20), timestamp: time(index))
        }
        tap.processStrokeTapEvent(type: .keyDown, location: CGPoint(x: 100, y: 180), timestamp: time(5))
        #expect(!tap.isStrokeTapEnabled)
        for index in 6..<10 {
            tap.processStrokeTapEvent(type: .mouseMoved, location: CGPoint(x: 100, y: 100 + Double(index) * 20), timestamp: time(index))
        }
        let release = tap.processKeyEvent(
            type: .flagsChanged, keyCode: 0, flags: [], isRepeat: false, location: CGPoint(x: 100, y: 300), timestamp: time(10)
        )
        #expect(!release.drop)
        #expect(release.replayPoint == nil)
        #expect(log.gestures.isEmpty)
    }

    @Test func anotherKeyCancelReportsOneStrokeWithoutGesture() throws {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(try #require(GestureTrigger(holding: [.control, .option])), driver: driver, log: log)
        _ = tap.processKeyEvent(
            type: .flagsChanged, keyCode: 0, flags: [.maskControl, .maskAlternate], isRepeat: false,
            location: CGPoint(x: 100, y: 100), timestamp: time(0)
        )
        for index in 1..<5 {
            tap.processStrokeTapEvent(type: .mouseMoved, location: CGPoint(x: 100, y: 100 + Double(index) * 20), timestamp: time(index))
        }
        tap.processStrokeTapEvent(type: .keyDown, location: CGPoint(x: 100, y: 180), timestamp: time(5))
        #expect(log.strokesWithoutGesture == 1)
        _ = tap.processKeyEvent(
            type: .flagsChanged, keyCode: 0, flags: [], isRepeat: false, location: CGPoint(x: 100, y: 180), timestamp: time(6)
        )
        #expect(log.strokesWithoutGesture == 1)
    }

    @Test func anotherKeyBeforeAnyMoveReportsOneStrokeWithoutGesture() throws {
        let driver = FakeStrokeTapDriver()
        let log = KeyTriggerLog()
        let tap = makeTap(try #require(GestureTrigger(holding: [.control, .option])), driver: driver, log: log)
        _ = tap.processKeyEvent(
            type: .flagsChanged, keyCode: 0, flags: [.maskControl, .maskAlternate], isRepeat: false,
            location: CGPoint(x: 100, y: 100), timestamp: time(0)
        )
        tap.processStrokeTapEvent(type: .keyDown, location: CGPoint(x: 100, y: 100), timestamp: time(1))
        #expect(!tap.isStrokeTapEnabled)
        #expect(log.strokesWithoutGesture == 1)
        #expect(log.gestures.isEmpty)
    }
}
