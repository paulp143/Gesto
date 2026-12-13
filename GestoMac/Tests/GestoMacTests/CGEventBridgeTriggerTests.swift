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

    @Test func gestureMaskPerTriggerKind() {
        func isSet(_ mask: CGEventMask, _ type: CGEventType) -> Bool { mask & (CGEventMask(1) << type.rawValue) != 0 }
        let right = CGEventBridge.gestureEventMask(for: .secondaryButtonDrag)
        #expect(isSet(right, .rightMouseDown) && isSet(right, .rightMouseUp) && !isSet(right, .otherMouseDown))
        let side = CGEventBridge.gestureEventMask(for: GestureTrigger(button: .other(3))!)
        #expect(isSet(side, .otherMouseDown) && !isSet(side, .rightMouseDown) && !isSet(side, .keyDown))
        let key = CGEventBridge.gestureEventMask(for: GestureTrigger(key: TriggerKey(code: 105, label: "F13")!))
        #expect(isSet(key, .keyDown) && isSet(key, .keyUp) && !isSet(key, .leftMouseDown) && !isSet(key, .flagsChanged))
        let modifiers = CGEventBridge.gestureEventMask(for: GestureTrigger(holding: [.control])!)
        #expect(isSet(modifiers, .flagsChanged) && !isSet(modifiers, .keyDown) && !isSet(modifiers, .leftMouseDown))
    }

    @Test func strokeMaskOnlyForKeyTriggers() {
        func isSet(_ mask: CGEventMask, _ type: CGEventType) -> Bool { mask & (CGEventMask(1) << type.rawValue) != 0 }
        #expect(CGEventBridge.strokeEventMask(for: .secondaryButtonDrag) == 0)
        #expect(CGEventBridge.strokeEventMask(for: .middleButtonDrag) == 0)
        let key = CGEventBridge.strokeEventMask(for: GestureTrigger(key: TriggerKey(code: 105, label: "F13")!))
        #expect(isSet(key, .mouseMoved) && isSet(key, .leftMouseDown) && isSet(key, .otherMouseDown) && !isSet(key, .keyDown))
        let modifiers = CGEventBridge.strokeEventMask(for: GestureTrigger(holding: [.control])!)
        #expect(isSet(modifiers, .keyDown) && isSet(modifiers, .mouseMoved))
    }

    @Test func menuMaskAddsRightButtonForNonRightTriggers() {
        func isSet(_ mask: CGEventMask, _ type: CGEventType) -> Bool { mask & (CGEventMask(1) << type.rawValue) != 0 }
        #expect(!isSet(CGEventBridge.menuEventMask(for: .secondaryButtonDrag), .rightMouseDown))
        #expect(isSet(CGEventBridge.menuEventMask(for: .middleButtonDrag), .rightMouseDown))
        #expect(isSet(CGEventBridge.menuEventMask(for: .shiftPrimaryButtonDrag), .rightMouseUp))
        #expect(isSet(CGEventBridge.menuEventMask(for: GestureTrigger(holding: [.control])!), .rightMouseDragged))
    }

    @Test func helpBarMaskAddsRightDownForNonRightTriggers() {
        func isSet(_ mask: CGEventMask, _ type: CGEventType) -> Bool { mask & (CGEventMask(1) << type.rawValue) != 0 }
        #expect(!isSet(CGEventBridge.helpBarDismissEventMask(for: .secondaryButtonDrag), .rightMouseDown))
        #expect(isSet(CGEventBridge.helpBarDismissEventMask(for: .optionPrimaryButtonDrag), .rightMouseDown))
        #expect(isSet(CGEventBridge.helpBarDismissEventMask(for: .optionPrimaryButtonDrag), .leftMouseDown))
    }

    @Test func triggerKeyInputMapsDownUpFlags() {
        #expect(CGEventBridge.triggerKeyInput(type: .keyDown, keyCode: 105, flags: [.maskCommand], isRepeat: true)
            == .keyDown(code: 105, modifiers: [.command], isRepeat: true))
        #expect(CGEventBridge.triggerKeyInput(type: .keyUp, keyCode: 105, flags: [], isRepeat: false) == .keyUp(code: 105))
        #expect(CGEventBridge.triggerKeyInput(type: .flagsChanged, keyCode: 0, flags: [.maskControl], isRepeat: false)
            == .modifiersChanged([.control]))
        #expect(CGEventBridge.triggerKeyInput(type: .keyDown, keyCode: 1_000_000, flags: [], isRepeat: false)
            == .keyDown(code: TriggerKeyInput.unidentifiedKeyCode, modifiers: [], isRepeat: false))
    }

    @Test func nonKeyTypesGiveNoKeyInput() {
        #expect(CGEventBridge.triggerKeyInput(type: .leftMouseDown, keyCode: 105, flags: [], isRepeat: false) == nil)
        #expect(CGEventBridge.triggerKeyInput(type: .mouseMoved, keyCode: 0, flags: [], isRepeat: false) == nil)
    }
}
