import CoreGraphics
import GestoCore
import Testing

@Suite("Event bridge triggers")
struct CGEventBridgeTriggerTests {
    @Test func pointerModifiersReadOnlyTheFourModifiers() {
        #expect(CGEventBridge.pointerModifiers(from: .maskAlternate) == [.option])
        #expect(CGEventBridge.pointerModifiers(from: [.maskAlternate, .maskAlphaShift]) == [.option])
        #expect(CGEventBridge.pointerModifiers(from: [.maskShift, .maskAlternate]) == [.shift, .option])
        #expect(CGEventBridge.pointerModifiers(from: .maskSecondaryFn) == [])
        #expect(CGEventBridge.pointerModifiers(from: .maskNonCoalesced) == [])
        #expect(CGEventBridge.pointerModifiers(from: [.maskCommand, .maskControl]) == [.command, .control])
    }

    @Test func eventFlagsRoundTripForEveryModifierSet() {
        let all: [PointerModifiers] = [
            [], [.shift], [.control], [.option], [.command],
            [.shift, .option], [.control, .command], [.shift, .control, .option, .command],
        ]
        for modifiers in all {
            #expect(CGEventBridge.pointerModifiers(from: CGEventBridge.eventFlags(for: modifiers)) == modifiers)
        }
    }

    @Test func otherButtonNumberTwoIsTheMiddleButton() {
        #expect(CGEventBridge.otherButton(2) == .middle)
    }

    @Test func sideButtonNumbersMapToOther() {
        #expect(CGEventBridge.otherButton(3) == .other(3))
        #expect(CGEventBridge.otherButton(4) == .other(4))
    }

    @Test func otherMouseDownWithButtonTwoIsMiddle() throws {
        let event = try #require(CGEventBridge.pointerEvent(
            type: .otherMouseDown, location: .zero, timestamp: 0, buttonNumber: 2
        ))
        #expect(event.button == .middle)
        #expect(event.phase == .down)
    }

    @Test func otherMouseWithoutButtonNumberStaysOther() throws {
        let event = try #require(CGEventBridge.pointerEvent(type: .otherMouseUp, location: .zero, timestamp: 0))
        #expect(event.button == .other(0))
        #expect(event.phase == .up)
    }

    @Test func leftDownCarriesItsModifiers() throws {
        let event = try #require(CGEventBridge.pointerEvent(
            type: .leftMouseDown, location: .zero, timestamp: 0, flags: [.maskAlternate, .maskAlphaShift]
        ))
        #expect(event.button == .primary)
        #expect(event.modifiers == [.option])
    }
}
