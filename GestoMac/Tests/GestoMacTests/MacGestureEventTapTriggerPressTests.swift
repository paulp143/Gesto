import CoreGraphics
import GestoCore
import Testing

@MainActor
private final class Counter {
    var count = 0
}

private func pointerEvent(
    _ phase: PointerEvent.Phase,
    button: PointerButton = .secondary,
    x: Double = 100,
    y: Double = 100,
    t: Double = 0
) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: t))
}

private func downStroke() -> [PointerEvent] {
    var events = [pointerEvent(.down, x: 100, y: 100)]
    for index in 1..<10 {
        events.append(pointerEvent(.dragged, x: 100, y: 100 + Double(index) * 20, t: Double(index) * 0.008))
    }
    events.append(pointerEvent(.up, x: 100, y: 300, t: 0.08))
    return events
}

@MainActor
@Suite("Event tap trigger press")
struct MacGestureEventTapTriggerPressTests {
    @Test("right down calls onTriggerPress once")
    func rightDownCallsOnTriggerPressOnce() {
        let counter = Counter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onTriggerPress: { counter.count += 1 }, onGesture: { _ in })
        _ = tap.process(pointerEvent(.down, button: .secondary))
        #expect(counter.count == 1)
    }

    @Test("right drag and up do not call")
    func rightDragAndUpDoNotCall() {
        let counter = Counter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onTriggerPress: { counter.count += 1 }, onGesture: { _ in })
        _ = tap.process(pointerEvent(.dragged, button: .secondary))
        _ = tap.process(pointerEvent(.up, button: .secondary))
        #expect(counter.count == 0)
    }

    @Test("left and other down do not call")
    func leftAndOtherDownDoNotCall() {
        let counter = Counter()
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onTriggerPress: { counter.count += 1 }, onGesture: { _ in })
        _ = tap.process(pointerEvent(.down, button: .primary))
        _ = tap.process(pointerEvent(.down, button: .other(3)))
        #expect(counter.count == 0)
    }

    @Test("trigger press is reported while the menu is open")
    func triggerPressIsReportedWhileTheMenuIsOpen() {
        let counter = Counter()
        let app = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let tap = MacGestureEventTap(
            menu: AppMenuTracker(apps: MenuSlots([.up: app])),
            opensMenu: { $0 == Gesture(.down) },
            isGestureDialogFrontmost: { _ in false },
            onTriggerPress: { counter.count += 1 },
            onGesture: { _ in }
        )
        for event in downStroke() { _ = tap.process(event) }
        #expect(tap.isMenuOpen)
        counter.count = 0
        _ = tap.process(pointerEvent(.down, button: .secondary))
        #expect(counter.count == 1)
    }

    @Test("default is a no-op")
    func defaultIsANoOp() {
        let tap = MacGestureEventTap(isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
        let decision = tap.process(pointerEvent(.down, button: .secondary))
        #expect(decision == .suppress)
    }
}
