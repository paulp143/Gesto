import Foundation
import Testing
@testable import GestoCore

@Suite("Pointer input")
struct PointerInputTests {
    @Test func triggerCases() {
        #expect(GestureTrigger.allCases == [
            .secondaryButtonDrag,
            .middleButtonDrag,
            .optionPrimaryButtonDrag,
            .controlPrimaryButtonDrag,
            .shiftPrimaryButtonDrag,
        ])
    }

    @Test func triggerRawValueIsStable() {
        #expect(GestureTrigger.secondaryButtonDrag.rawValue == "secondaryButtonDrag")
    }

    @Test func triggerRoundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode([GestureTrigger.secondaryButtonDrag])
        let decoded = try JSONDecoder().decode([GestureTrigger].self, from: data)
        #expect(decoded == [.secondaryButtonDrag])
    }

    @Test(arguments: PointerButton.allCases)
    func secondaryButtonDragMatchesOnlySecondary(button: PointerButton) {
        for phase in PointerEvent.Phase.allCases {
            let event = PointerEvent(phase, button: button, at: GesturePoint(x: 0, y: 0, timestamp: 0))
            #expect(GestureTrigger.secondaryButtonDrag.matches(event) == (button == .secondary))
        }
    }

    @Test func pointerEventEquality() {
        let point = GesturePoint(x: 1, y: 2, timestamp: 3)
        let base = PointerEvent(.down, button: .secondary, at: point)
        #expect(base == PointerEvent(.down, button: .secondary, at: point))
        #expect(base != PointerEvent(.up, button: .secondary, at: point))
        #expect(base != PointerEvent(.down, button: .primary, at: point))
        #expect(base != PointerEvent(.down, button: .secondary, at: GesturePoint(x: 1, y: 2, timestamp: 4)))
    }
}
