import CoreGraphics
import GestoCore
import Testing

@Suite("CGEventBridge")
struct CGEventBridgeTests {
    /// `CGEvent.timestamp` is nanoseconds since system startup on every Mac (including Apple
    /// silicon, where the mach timebase is not 1:1). A 125 Hz mouse therefore produces events
    /// 8_000_000 ticks apart, which must map to 8 ms. Real recordings showed 333 ms before the
    /// conversion was fixed.
    @Test func timestampIsConvertedFromNanosecondsToSeconds() throws {
        let first = try #require(CGEventBridge.pointerEvent(type: .rightMouseDown, location: .zero, timestamp: 1_000_000_000))
        let second = try #require(CGEventBridge.pointerEvent(type: .rightMouseDragged, location: .zero, timestamp: 1_008_000_000))
        #expect(first.point.timestamp == 1.0)
        #expect(abs((second.point.timestamp - first.point.timestamp) - 0.008) < 1e-9)
    }

    @Test func mapsButtonAndPhase() throws {
        let event = try #require(CGEventBridge.pointerEvent(type: .rightMouseUp, location: CGPoint(x: 3, y: 4), timestamp: 0))
        #expect(event.phase == .up)
        #expect(event.button == .secondary)
        #expect(event.point.x == 3)
        #expect(event.point.y == 4)
    }

    @Test func ignoresUnrelatedEventTypes() {
        #expect(CGEventBridge.pointerEvent(type: .keyDown, location: .zero, timestamp: 0) == nil)
    }

    // MARK: - Menu event routing

    @Test(arguments: [
        (CGEventType.keyDown, true),
        (CGEventType.keyUp, false),
    ] as [(CGEventType, Bool)])
    func escapeMapsToItsPhase(type: CGEventType, isDown: Bool) {
        #expect(CGEventBridge.cancelKeyPhase(type: type, keyCode: 53, flags: []) == isDown)
    }

    @Test func escapeWithCommandOptionOrControlPassesThrough() {
        for flags: CGEventFlags in [.maskCommand, .maskAlternate, .maskControl, [.maskCommand, .maskAlternate]] {
            #expect(CGEventBridge.cancelKeyPhase(type: .keyDown, keyCode: 53, flags: flags) == nil)
        }
    }

    @Test func escapeKeyUpIsReportedEvenWithModifiers() {
        for flags: CGEventFlags in [.maskCommand, .maskAlternate, .maskControl, [.maskCommand, .maskAlternate]] {
            #expect(CGEventBridge.cancelKeyPhase(type: .keyUp, keyCode: 53, flags: flags) == false)
        }
    }

    @Test func escapeWithShiftIsStillTheCancelKey() {
        #expect(CGEventBridge.cancelKeyPhase(type: .keyDown, keyCode: 53, flags: .maskShift) == true)
    }

    @Test func otherKeysAndMouseTypesAreNotTheCancelKey() {
        #expect(CGEventBridge.cancelKeyPhase(type: .keyDown, keyCode: 0, flags: []) == nil)
        #expect(CGEventBridge.cancelKeyPhase(type: .leftMouseDown, keyCode: 53, flags: []) == nil)
        #expect(CGEventBridge.cancelKeyPhase(type: .flagsChanged, keyCode: 53, flags: []) == nil)
    }

    @Test func menuMaskCoversLeftOtherMoveAndKeyEventsButNoRightButton() {
        func isSet(_ type: CGEventType) -> Bool {
            CGEventBridge.menuEventMask(for: .secondaryButtonDrag) & (CGEventMask(1) << type.rawValue) != 0
        }
        let wanted: [CGEventType] = [
            .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            .otherMouseDown, .otherMouseDragged, .otherMouseUp,
            .mouseMoved,
            .keyDown, .keyUp,
        ]
        #expect(wanted.allSatisfy(isSet))
        #expect(![CGEventType.rightMouseDown, .rightMouseDragged, .rightMouseUp, .flagsChanged].contains(where: isSet))
    }

    @Test func helpBarMaskHasOnlyLeftAndOtherDown() {
        func isSet(_ type: CGEventType) -> Bool {
            CGEventBridge.helpBarDismissEventMask(for: .secondaryButtonDrag) & (CGEventMask(1) << type.rawValue) != 0
        }
        #expect(isSet(.leftMouseDown))
        #expect(isSet(.otherMouseDown))
        let notSet: [CGEventType] = [
            .rightMouseDown, .rightMouseUp,
            .leftMouseUp, .leftMouseDragged,
            .otherMouseUp, .mouseMoved,
            .keyDown, .keyUp,
        ]
        #expect(notSet.allSatisfy { !isSet($0) })
    }
}

