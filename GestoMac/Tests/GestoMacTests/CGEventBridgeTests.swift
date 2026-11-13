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
}
