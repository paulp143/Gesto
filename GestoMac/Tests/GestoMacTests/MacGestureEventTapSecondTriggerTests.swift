import CoreGraphics
import Foundation
import GestoCore
import Testing

@MainActor
private final class SecondTriggerLog {
    var gestures: [Gesture] = []
    var captures: [GestureCapture] = []
    var searchMenus = 0
    var functionMenus = 0
    var presses = 0
    var strokesWithoutGesture = 0
    var strokeTapEnabled: [Bool] = []

    var strokeTapDriver: StrokeTapDriver {
        StrokeTapDriver(
            install: { _, _ in NSObject() },
            setEnabled: { _, enabled in self.strokeTapEnabled.append(enabled) },
            remove: { _ in }
        )
    }
}

private let hold = GestureTrigger(holding: [.control, .option])!
private let f13 = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!)
private let holdFlags: CGEventFlags = [.maskControl, .maskAlternate]

/// Two triggers in the event tap (issue #376).
@MainActor
@Suite("Event tap second trigger")
struct MacGestureEventTapSecondTriggerTests {
    private func makeTap(
        _ first: GestureTrigger = .secondaryButtonDrag,
        _ second: GestureTrigger?,
        _ log: SecondTriggerLog,
        menu: Bool = false,
        search: Bool = false,
        function: Bool = false,
        blocked: Bool = false,
        dialog: Bool = false
    ) -> MacGestureEventTap {
        MacGestureEventTap(
            trigger: first,
            secondTrigger: second,
            menu: AppMenuTracker(apps: MenuSlots([.up: LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!])),
            opensMenu: { _ in menu },
            strokeTapDriver: log.strokeTapDriver,
            opensSearchMenu: { _ in search },
            onSearchMenuRequest: { _, _ in log.searchMenus += 1 },
            opensFunctionMenu: { _ in function },
            onFunctionMenuRequest: { _, _ in log.functionMenus += 1 },
            blockState: GestureBlockState(isFrontmostAppDisabled: blocked),
            isGestureDialogFrontmost: { _ in dialog },
            onTriggerPress: { log.presses += 1 },
            onStrokeWithoutGesture: { log.strokesWithoutGesture += 1 },
            onGesture: { log.gestures.append($0) }
        )
    }

    private func location(_ step: Int) -> CGPoint { CGPoint(x: 100, y: 100 + Double(step) * 20) }
    private func time(_ step: Int) -> CGEventTimestamp { CGEventTimestamp(step) * 8_000_000 }

    private func pointer(_ phase: PointerEvent.Phase, _ button: PointerButton, _ step: Int, _ modifiers: PointerModifiers = []) -> PointerEvent {
        PointerEvent(
            phase, button: button, at: CGEventBridge.gesturePoint(location: location(step), timestamp: time(step)), modifiers: modifiers
        )
    }

    @discardableResult
    private func key(_ tap: MacGestureEventTap, _ type: CGEventType, _ step: Int, flags: CGEventFlags = []) -> MacGestureEventTap.KeyEventOutcome {
        tap.processKeyEvent(
            type: type, keyCode: type == .flagsChanged ? 0 : 105, flags: flags, isRepeat: false, location: location(step), timestamp: time(step)
        )
    }

    private func move(_ tap: MacGestureEventTap, _ steps: Range<Int>) {
        for step in steps { tap.processStrokeTapEvent(type: .mouseMoved, location: location(step), timestamp: time(step)) }
    }

    /// Draws ↓ with `trigger`.
    private func drawDown(_ tap: MacGestureEventTap, with trigger: GestureTrigger) {
        switch trigger.input {
        case .button(let button):
            // A real keyboard reports the modifiers before the press and their release after it.
            if !trigger.modifiers.isEmpty {
                key(tap, .flagsChanged, 0, flags: CGEventBridge.eventFlags(for: trigger.modifiers))
            }
            _ = tap.process(pointer(.down, button, 0, trigger.modifiers))
            for step in 1..<10 { _ = tap.process(pointer(.dragged, button, step, trigger.modifiers)) }
            _ = tap.process(pointer(.up, button, 10, trigger.modifiers))
            if !trigger.modifiers.isEmpty { key(tap, .flagsChanged, 10) }
        case .key:
            key(tap, .keyDown, 0)
            move(tap, 1..<10)
            key(tap, .keyUp, 10)
        case .modifiers:
            key(tap, .flagsChanged, 0, flags: CGEventBridge.eventFlags(for: trigger.modifiers))
            move(tap, 1..<10)
            key(tap, .flagsChanged, 10)
        }
    }

    @Test("both triggers draw the same gesture in turn, for every pair of kinds")
    func everyPairDraws() {
        let triggers: [GestureTrigger] = [.secondaryButtonDrag, .optionPrimaryButtonDrag, f13, hold]
        for first in triggers {
            for second in triggers where second != first {
                let log = SecondTriggerLog()
                let tap = makeTap(first, second, log)
                for trigger in [first, second, first, second] {
                    drawDown(tap, with: trigger)
                    #expect(tap.strokeTrigger == trigger)
                }
                #expect(log.gestures == Array(repeating: Gesture(.down), count: 4))
                #expect(log.presses == 4)
                #expect(!tap.isStrokeTapEnabled)
            }
        }
    }

    @Test("a press without a stroke is replayed with the trigger that swallowed it")
    func replayUsesTheRightTrigger() {
        let tap = makeTap(.secondaryButtonDrag, f13, SecondTriggerLog())
        key(tap, .keyDown, 0)
        #expect(key(tap, .keyUp, 0).replayPoint != nil)
        #expect(tap.strokeTrigger == f13)
        _ = tap.process(pointer(.down, .secondary, 0))
        let start = CGEventBridge.gesturePoint(location: location(0), timestamp: time(0))
        #expect(tap.process(pointer(.up, .secondary, 0)) == .replayClick(at: start))
        #expect(tap.strokeTrigger == .secondaryButtonDrag)
    }

    @Test("a trigger click during a ⌃⌥ stroke starts a new stroke and stops the stroke tap")
    func triggerClickReplacesKeyStroke() {
        let log = SecondTriggerLog()
        let tap = makeTap(.secondaryButtonDrag, hold, log)
        key(tap, .flagsChanged, 0, flags: holdFlags)
        move(tap, 1..<5)
        #expect(tap.isStrokeTapEnabled)
        #expect(tap.process(pointer(.down, .secondary, 0, [.control, .option])) == .suppress)
        #expect(!tap.isStrokeTapEnabled)
        for step in 1..<10 { _ = tap.process(pointer(.dragged, .secondary, step, [.control, .option])) }
        _ = tap.process(pointer(.up, .secondary, 10, [.control, .option]))
        key(tap, .flagsChanged, 11)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test("a button of the main tap that is no trigger passes and stops the key stroke")
    func otherButtonOfTheMainTapCancels() {
        let log = SecondTriggerLog()
        let tap = makeTap(.middleButtonDrag, hold, log)
        key(tap, .flagsChanged, 0, flags: holdFlags)
        #expect(tap.process(pointer(.down, .other(3), 1)) == .passThrough)
        #expect(!tap.isStrokeTapEnabled)
        key(tap, .flagsChanged, 10)
        #expect(log.gestures.isEmpty)
    }

    @Test("a trigger key during a mouse stroke reaches the app and keeps the stroke tap off")
    func keyDuringMouseStroke() {
        let log = SecondTriggerLog()
        let tap = makeTap(.secondaryButtonDrag, f13, log)
        _ = tap.process(pointer(.down, .secondary, 0))
        #expect(!key(tap, .keyDown, 1).drop)
        #expect(!key(tap, .keyUp, 2).drop)
        #expect(!tap.isStrokeTapEnabled)
        for step in 3..<10 { _ = tap.process(pointer(.dragged, .secondary, step)) }
        _ = tap.process(pointer(.up, .secondary, 10))
        #expect(log.gestures == [Gesture(.down)])
        #expect(log.presses == 1)
    }

    @Test("every menu opens with both triggers", arguments: [GestureTrigger.secondaryButtonDrag, hold])
    func menusOpenWithBoth(_ trigger: GestureTrigger) {
        let app = makeTap(.secondaryButtonDrag, hold, SecondTriggerLog(), menu: true)
        drawDown(app, with: trigger)
        #expect(app.isMenuOpen)
        let log = SecondTriggerLog()
        drawDown(makeTap(.secondaryButtonDrag, hold, log, search: true), with: trigger)
        drawDown(makeTap(.secondaryButtonDrag, hold, log, function: true), with: trigger)
        #expect(log.searchMenus == 1)
        #expect(log.functionMenus == 1)
    }

    @Test("a blocked app and the gesture dialog keep both triggers", arguments: [GestureTrigger.secondaryButtonDrag, hold, f13])
    func blockedForBoth(_ trigger: GestureTrigger) {
        let other: GestureTrigger = trigger == .secondaryButtonDrag ? hold : .secondaryButtonDrag
        for dialog in [true, false] {
            let log = SecondTriggerLog()
            let tap = makeTap(other, trigger, log, blocked: !dialog, dialog: dialog)
            drawDown(tap, with: trigger)
            #expect(log.gestures.isEmpty)
            #expect(!tap.isStrokeTapEnabled)
        }
    }

    @Test("a capture takes the stroke of either trigger", arguments: [GestureTrigger.secondaryButtonDrag, hold])
    func captureWithBoth(_ trigger: GestureTrigger) {
        let log = SecondTriggerLog()
        let tap = makeTap(.secondaryButtonDrag, hold, log)
        tap.beginCapture { log.captures.append($0) }
        drawDown(tap, with: trigger)
        #expect(log.captures == [.gesture(Gesture(.down))])
        #expect(log.gestures.isEmpty)
    }

    @Test("changing the second trigger drops the stroke and works at once")
    func liveChange() {
        let log = SecondTriggerLog()
        let tap = makeTap(.secondaryButtonDrag, hold, log)
        key(tap, .flagsChanged, 0, flags: holdFlags)
        #expect(tap.setTrigger(.secondaryButtonDrag, second: f13))
        #expect(tap.triggers == GestureTriggers(.secondaryButtonDrag, second: f13))
        #expect(!tap.isStrokeTapEnabled)
        key(tap, .flagsChanged, 1)
        #expect(log.gestures.isEmpty)
        drawDown(tap, with: f13)
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test("a late notice about the disabled stroke tap keeps a mouse stroke")
    func lateStrokeTapNotice() {
        let log = SecondTriggerLog()
        let tap = makeTap(.secondaryButtonDrag, hold, log)
        _ = tap.process(pointer(.down, .secondary, 0))
        tap.recoverFromDisabledStrokeTap(timedOut: false)
        for step in 1..<10 { _ = tap.process(pointer(.dragged, .secondary, step)) }
        _ = tap.process(pointer(.up, .secondary, 10))
        #expect(log.gestures == [Gesture(.down)])
    }

    @Test("a shortcut of the key trigger's modifiers that cancels a ⌃⌥ stroke reports it once")
    func shortcutCancelReportsOnce() {
        let log = SecondTriggerLog()
        let tap = makeTap(hold, f13, log)
        key(tap, .flagsChanged, 0, flags: holdFlags)
        move(tap, 1..<5)
        // ⌃⌥← (key code 123) reaches the main tap, because F13 listens to key downs.
        let outcome = tap.processKeyEvent(
            type: .keyDown, keyCode: 123, flags: holdFlags, isRepeat: false, location: location(5), timestamp: time(5)
        )
        #expect(!outcome.drop)
        #expect(log.strokesWithoutGesture == 1)
        #expect(log.gestures.isEmpty)
        key(tap, .flagsChanged, 6)
        #expect(log.strokesWithoutGesture == 1)
    }
}
