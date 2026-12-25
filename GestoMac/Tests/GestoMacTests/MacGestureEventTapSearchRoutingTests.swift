import CoreGraphics
import Foundation
import GestoCore
import Testing

@MainActor
private final class RoutingRecord {
    private(set) var requests: [(gesture: Gesture, point: GesturePoint)] = []
    private(set) var gestures: [Gesture] = []

    func request(_ gesture: Gesture, _ point: GesturePoint) {
        requests.append((gesture, point))
    }

    func gesture(_ gesture: Gesture) {
        gestures.append(gesture)
    }
}

/// Routing of the search menu gesture in the event tap (issue #229): the stroke ends in a request for the
/// menu and never in a normal gesture delivery.
@MainActor
@Suite("Event tap search menu routing")
struct MacGestureEventTapSearchRoutingTests {
    private let downRight = Gesture(.down, .right)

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

    @Test func enabledSearchGestureRequestsTheMenuAndIsNotDelivered() {
        let record = RoutingRecord()
        let tap = MacGestureEventTap(
            opensSearchMenu: { $0 == Gesture(.down, .right) },
            onSearchMenuRequest: { record.request($0, $1) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { record.gesture($0) }
        )
        drawDownRight(tap)
        #expect(record.requests.count == 1)
        #expect(record.requests.first?.gesture == downRight)
        #expect(record.requests.first?.point == GesturePoint(x: 280, y: 300, timestamp: 0.2))
        #expect(record.gestures.isEmpty)
    }

    @Test func disabledSearchGestureIsDeliveredAsAnyOtherGesture() {
        let record = RoutingRecord()
        let tap = MacGestureEventTap(
            opensSearchMenu: { _ in false },
            onSearchMenuRequest: { record.request($0, $1) },
            isGestureDialogFrontmost: { _ in false },
            onGesture: { record.gesture($0) }
        )
        drawDownRight(tap)
        #expect(record.requests.isEmpty)
        #expect(record.gestures == [downRight])
    }
}
