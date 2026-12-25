import CoreGraphics
import Foundation
import GestoCore
import Testing

@MainActor
private final class FunctionRoutingRecord {
    private(set) var requests: [(gesture: Gesture, point: GesturePoint)] = []
    private(set) var gestures: [Gesture] = []

    func request(_ gesture: Gesture, _ point: GesturePoint) {
        requests.append((gesture, point))
    }

    func gesture(_ gesture: Gesture) {
        gestures.append(gesture)
    }
}

/// Routing of the function menu gesture ↓→↓ in the event tap (issue #318): the stroke ends in a request for
/// the menu and never in a normal gesture delivery. The search menu gesture ↓→ keeps its own route.
@MainActor
@Suite("Event tap function menu routing")
struct MacGestureEventTapFunctionMenuRoutingTests {
    private let downRightDown = Gesture(.down, .right, .down)
    private let downRight = Gesture(.down, .right)

    /// Draws `legs` with the secondary button, each leg 90 points long, and ends at the last point.
    private func draw(_ tap: MacGestureEventTap, legs: [(dx: Double, dy: Double)]) {
        func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, _ t: Double) -> PointerEvent {
            PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
        }
        var x = 100.0
        var y = 100.0
        var time = 0.0
        _ = tap.process(event(.down, x, y, time))
        for leg in legs {
            for _ in 1..<10 {
                time += 0.008
                x += leg.dx / 9
                y += leg.dy / 9
                _ = tap.process(event(.dragged, x, y, time))
            }
        }
        time += 0.2
        _ = tap.process(event(.up, x, y, time))
    }

    private var downRightDownLegs: [(dx: Double, dy: Double)] { [(0, 90), (90, 0), (0, 90)] }
    private var downRightLegs: [(dx: Double, dy: Double)] { [(0, 90), (90, 0)] }

    @Test func functionMenuGestureGoesToRequestNotOnGesture() {
        let record = FunctionRoutingRecord()
        let tap = MacGestureEventTap(
            opensFunctionMenu: { $0 == Gesture(.down, .right, .down) },
            onFunctionMenuRequest: { record.request($0, $1) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { record.gesture($0) }
        )
        draw(tap, legs: downRightDownLegs)
        #expect(record.requests.count == 1)
        #expect(record.requests.first?.gesture == downRightDown)
        #expect(record.gestures.isEmpty)
    }

    @Test func disabledFunctionMenuFallsThroughToOnGesture() {
        let record = FunctionRoutingRecord()
        let tap = MacGestureEventTap(
            opensFunctionMenu: { _ in false },
            onFunctionMenuRequest: { record.request($0, $1) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { record.gesture($0) }
        )
        draw(tap, legs: downRightDownLegs)
        #expect(record.requests.isEmpty)
        #expect(record.gestures == [downRightDown])
    }

    @Test func searchMenuStillWinsOnDownRight() {
        let record = FunctionRoutingRecord()
        let tap = MacGestureEventTap(
            opensSearchMenu: { $0 == Gesture(.down, .right) },
            onSearchMenuRequest: { record.request($0, $1) },
            opensFunctionMenu: { $0 == Gesture(.down, .right, .down) },
            onFunctionMenuRequest: { record.request($0, $1) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { record.gesture($0) }
        )
        draw(tap, legs: downRightLegs)
        #expect(record.requests.map(\.gesture) == [downRight])
        #expect(record.gestures.isEmpty)
    }
}
