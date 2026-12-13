import Foundation
import Testing
@testable import GestoCore

@Suite("Pointer input")
struct PointerInputTests {
    @Test func triggerCases() {
        #expect(GestureTrigger.presets == [
            .secondaryButtonDrag,
            .middleButtonDrag,
            .optionPrimaryButtonDrag,
            .controlPrimaryButtonDrag,
            .shiftPrimaryButtonDrag,
        ])
    }

    @Test func triggerIdentifierIsStable() {
        #expect(GestureTrigger.secondaryButtonDrag.presetIdentifier == "secondaryButtonDrag")
    }

    @Test func triggerIdentifierRoundTrips() {
        #expect(GestureTrigger(presetIdentifier: "secondaryButtonDrag") == .secondaryButtonDrag)
    }

    @Test func otherButtonKeepsItsNumber() {
        #expect(PointerButton.other(3).number == 3)
        #expect(PointerButton.other(4).number == 4)
    }

    @Test func buttonNumberRoundTrips() {
        #expect(PointerButton.primary.number == 0)
        #expect(PointerButton.secondary.number == 1)
        #expect(PointerButton.middle.number == 2)
        for number in 0...8 {
            #expect(PointerButton(number: number)?.number == number)
        }
        #expect(PointerButton(number: 2) == .middle)
    }

    @Test func negativeButtonNumberIsInvalid() {
        #expect(PointerButton(number: -1) == nil)
    }

    @Test(arguments: [PointerButton.primary, .secondary, .middle, .other(3)])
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
