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

    private var maskTriggers: [GestureTrigger] {
        [
            .secondaryButtonDrag, .middleButtonDrag, .optionPrimaryButtonDrag,
            GestureTrigger(key: TriggerKey(code: 105, label: "F13")!), GestureTrigger(holding: [.control, .option])!,
        ]
    }

    @Test func masksWithoutASecondTriggerAreUnchanged() {
        for trigger in maskTriggers {
            let single = GestureTriggers(trigger)
            #expect(CGEventBridge.gestureEventMask(for: single) == CGEventBridge.gestureEventMask(for: trigger))
            #expect(CGEventBridge.strokeEventMask(for: single) == CGEventBridge.strokeEventMask(for: trigger))
            #expect(CGEventBridge.menuEventMask(for: single) == CGEventBridge.menuEventMask(for: trigger))
            #expect(CGEventBridge.helpBarDismissEventMask(for: single) == CGEventBridge.helpBarDismissEventMask(for: trigger))
        }
    }

    @Test func twoTriggersReportEveryEventToOneTapOnly() {
        for first in maskTriggers {
            for second in maskTriggers where second != first {
                let pair = GestureTriggers(first, second: second)
                let main = CGEventBridge.gestureEventMask(for: pair)
                let stroke = CGEventBridge.strokeEventMask(for: pair)
                #expect(main == CGEventBridge.gestureEventMask(for: first) | CGEventBridge.gestureEventMask(for: second))
                #expect(main & stroke == 0)
                let needed = CGEventBridge.strokeEventMask(for: first) | CGEventBridge.strokeEventMask(for: second)
                #expect(needed & ~(main | stroke) == 0)
            }
        }
    }

    @Test func menuAndHelpBarLeaveTheRightButtonToTheMainTap() {
        let rightDown = CGEventMask(1) << CGEventType.rightMouseDown.rawValue
        let withRight = GestureTriggers(.middleButtonDrag, second: .secondaryButtonDrag)
        let withoutRight = GestureTriggers(.middleButtonDrag, second: .optionPrimaryButtonDrag)
        #expect(CGEventBridge.menuEventMask(for: withRight) & rightDown == 0)
        #expect(CGEventBridge.menuEventMask(for: withoutRight) & rightDown != 0)
        #expect(CGEventBridge.helpBarDismissEventMask(for: withRight) & rightDown == 0)
        #expect(CGEventBridge.helpBarDismissEventMask(for: withoutRight) & rightDown != 0)
    }
}
