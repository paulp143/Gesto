import GestoCore
import XCTest
@testable import GestoLinuxKit

/// The frame path runs for every mouse report, so it must stay far below a millisecond.
final class GestureFrameEnginePerformanceTests: XCTestCase {
    private static func button(_ value: Int32) -> [InputEvent] {
        [InputEvent(type: EventType.key, code: EventCode.btnRight, value: value), .synReport()]
    }

    private static let drag: [InputEvent] = [
        InputEvent(type: EventType.rel, code: EventCode.relX, value: 3),
        .synReport(),
    ]

    func testFrameProcessingStaysBelowFiveMicrosecondsOnAverage() {
        var engine = GestureFrameEngine(tracker: StrokeTracker(configuration: RecognizerConfiguration(minimumSegmentLength: 80)))
        var output: [InputEvent] = []
        output.reserveCapacity(16)
        let down = Self.button(1)
        let up = Self.button(0)
        let frames = 100_000
        var delivered = 0

        let clock = ContinuousClock()
        let elapsed = clock.measure {
            var index = 0
            while index < frames {
                // One stroke is down, 98 drags and up; all 100 frames go through the engine.
                _ = engine.process(down, into: &output)
                output.removeAll(keepingCapacity: true)
                for _ in 0..<98 {
                    _ = engine.process(Self.drag, into: &output)
                    output.removeAll(keepingCapacity: true)
                }
                if engine.process(up, into: &output) != nil { delivered += 1 }
                output.removeAll(keepingCapacity: true)
                index += 100
            }
        }
        XCTAssertEqual(delivered, frames / 100, "every stroke must still end")
        let microseconds = Double(elapsed.components.attoseconds) / 1e12 + Double(elapsed.components.seconds) * 1e6
        XCTAssertLessThan(microseconds / Double(frames), 5, "average per frame in microseconds")
    }

    /// Issue #177: with the trail tick path active (timestamps advance 8 ms per frame, so every second frame
    /// of a visible stroke is a tick) the frame path stays below the same bound.
    func testFrameProcessingWithTrailTicksStaysBelowFiveMicrosecondsOnAverage() {
        var engine = GestureFrameEngine(tracker: StrokeTracker(configuration: RecognizerConfiguration(minimumSegmentLength: 80)))
        var output: [InputEvent] = []
        output.reserveCapacity(16)
        let down = Self.button(1)
        let up = Self.button(0)
        // 98 distinct frames, 8 ms apart, built once so the measurement covers the engine only.
        let drags: [[InputEvent]] = (0..<98).map { index in
            let microseconds = index * 8_000
            return [
                InputEvent(type: EventType.rel, code: EventCode.relX, value: 3),
                .synReport(seconds: 100 + microseconds / 1_000_000, microseconds: microseconds % 1_000_000),
            ]
        }
        let frames = 100_000
        var delivered = 0
        var ticks = 0

        let clock = ContinuousClock()
        let elapsed = clock.measure {
            var index = 0
            while index < frames {
                _ = engine.process(down, into: &output)
                output.removeAll(keepingCapacity: true)
                for drag in drags {
                    _ = engine.process(drag, into: &output)
                    output.removeAll(keepingCapacity: true)
                    if engine.takeTrailTick() { ticks += 1 }
                }
                if engine.process(up, into: &output) != nil { delivered += 1 }
                output.removeAll(keepingCapacity: true)
                index += 100
            }
        }
        XCTAssertEqual(delivered, frames / 100, "every stroke must still end")
        XCTAssertGreaterThan(ticks, 0, "the tick path must actually run")
        let microseconds = Double(elapsed.components.attoseconds) / 1e12 + Double(elapsed.components.seconds) * 1e6
        XCTAssertLessThan(microseconds / Double(frames), 5, "average per frame in microseconds")
    }
}
