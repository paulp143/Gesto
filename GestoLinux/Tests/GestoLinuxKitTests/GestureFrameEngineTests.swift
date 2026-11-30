import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("GestureFrameEngine")
struct GestureFrameEngineTests {
    // MARK: Helpers

    private static func rel(_ dx: Int32, _ dy: Int32) -> [InputEvent] {
        var events: [InputEvent] = []
        if dx != 0 { events.append(InputEvent(type: EventType.rel, code: EventCode.relX, value: dx)) }
        if dy != 0 { events.append(InputEvent(type: EventType.rel, code: EventCode.relY, value: dy)) }
        return events
    }

    private static func button(_ code: UInt16, _ value: Int32) -> InputEvent {
        InputEvent(type: EventType.key, code: code, value: value)
    }

    private static func scan() -> InputEvent {
        InputEvent(type: EventType.msc, code: EventCode.mscScan, value: 0x90002)
    }

    /// A frame ends with SYN_REPORT.
    private static func frame(_ events: [InputEvent]) -> [InputEvent] {
        events + [.synReport()]
    }

    private static func engine(segment: Double = 20, maximumDirections: Int = 8) -> GestureFrameEngine {
        GestureFrameEngine(tracker: StrokeTracker(
            configuration: RecognizerConfiguration(minimumSegmentLength: segment, maximumDirections: maximumDirections)
        ))
    }

    /// Runs frames through the engine and returns the combined output and the last non-nil end.
    private static func run(_ engine: inout GestureFrameEngine, _ frames: [[InputEvent]]) -> (output: [InputEvent], end: StrokeEnd?) {
        var output: [InputEvent] = []
        var end: StrokeEnd?
        for frame in frames {
            if let result = engine.process(frame, into: &output) { end = result }
        }
        return (output, end)
    }

    private static func containsRightButton(_ events: [InputEvent]) -> Bool {
        events.contains { $0.type == EventType.key && $0.code == EventCode.btnRight }
    }

    // MARK: Tests

    @Test func motionOnlyFrameIsForwardedUnchanged() {
        var engine = Self.engine()
        let input = Self.frame(Self.rel(5, -3))
        let result = Self.run(&engine, [input])
        #expect(result.output == input)
        #expect(result.end == nil)
    }

    @Test func rightDownDropsButtonAndScanButKeepsMotion() {
        var engine = Self.engine()
        let result = Self.run(&engine, [Self.frame([Self.scan(), Self.button(EventCode.btnRight, 1)] + Self.rel(3, 0))])
        #expect(result.output == Self.frame(Self.rel(3, 0)))
        #expect(engine.isStrokeActive)
    }

    @Test func rightDownAloneWritesNoEmptyFrame() {
        var engine = Self.engine()
        let result = Self.run(&engine, [Self.frame([Self.scan(), Self.button(EventCode.btnRight, 1)])])
        #expect(result.output.isEmpty)
    }

    @Test func clickWithoutMotionReplaysAndEndsWithoutGesture() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.output == GestureFrameEngine.replayFrames())
        #expect(result.end == .withoutGesture)
        #expect(!engine.isStrokeActive)
    }

    @Test func clickWithinRadiusReplaysAndForwardsMotion() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(10, 0)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.output == Self.frame(Self.rel(10, 0)) + GestureFrameEngine.replayFrames())
        #expect(result.end == .withoutGesture)
    }

    @Test func leftStrokeDeliversLeftGestureWithoutRightButton() {
        var engine = Self.engine()
        var frames = [Self.frame([Self.button(EventCode.btnRight, 1)])]
        for _ in 0..<5 { frames.append(Self.frame(Self.rel(-20, 0))) }
        frames.append(Self.frame([Self.button(EventCode.btnRight, 0)]))
        let result = Self.run(&engine, frames)
        #expect(result.end == .gesture(Gesture(.left)))
        #expect(!Self.containsRightButton(result.output))
        #expect(result.output.filter { $0.type == EventType.rel && $0.code == EventCode.relX }.count == 5)
    }

    @Test func downThenRightDeliversDownRight() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(0, 100)),
            Self.frame(Self.rel(100, 0)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .gesture(Gesture(.down, .right)))
    }

    @Test func overflowEndsWithoutGestureAndWithoutReplay() {
        var engine = Self.engine(maximumDirections: 2)
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(100, 0)),
            Self.frame(Self.rel(0, 100)),
            Self.frame(Self.rel(-100, 0)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .withoutGesture)
        #expect(!Self.containsRightButton(result.output))
    }

    @Test func otherButtonsAndWheelsPassWhileIdleAndDuringStroke() {
        var engine = Self.engine()
        let others = [
            Self.button(EventCode.btnLeft, 1),
            Self.button(EventCode.btnMiddle, 1),
            InputEvent(type: EventType.rel, code: EventCode.relWheel, value: 1),
            InputEvent(type: EventType.rel, code: EventCode.relWheelHiRes, value: 120),
        ]
        let idle = Self.run(&engine, [Self.frame(others)])
        #expect(idle.output == Self.frame(others))
        _ = Self.run(&engine, [Self.frame([Self.button(EventCode.btnRight, 1)])])
        let during = Self.run(&engine, [Self.frame(others)])
        #expect(during.output == Self.frame(others))
    }

    @Test func autorepeatOfRightButtonIsDroppedDuringStroke() {
        var engine = Self.engine()
        _ = Self.run(&engine, [Self.frame([Self.button(EventCode.btnRight, 1)])])
        let result = Self.run(&engine, [Self.frame([Self.button(EventCode.btnRight, 2)] + Self.rel(1, 0))])
        #expect(!Self.containsRightButton(result.output))
        #expect(result.output.contains { $0.type == EventType.rel && $0.code == EventCode.relX })
    }

    @Test func motionBeforeRightDownInSameFrameIsNotPartOfTheStroke() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame(Self.rel(50, 0) + [Self.button(EventCode.btnRight, 1)]),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .withoutGesture)
        #expect(result.output.suffix(4) == GestureFrameEngine.replayFrames()[...])
    }

    @Test func cancelStrokeForwardsTheLaterPhysicalUp() {
        var engine = Self.engine()
        _ = Self.run(&engine, [Self.frame([Self.button(EventCode.btnRight, 1)])])
        // `cancelStroke()` mutates, so it cannot be called inside the `#expect` autoclosure.
        let firstCancel = engine.cancelStroke()
        let secondCancel = engine.cancelStroke()
        #expect(firstCancel)
        #expect(!secondCancel)
        let result = Self.run(&engine, [Self.frame([Self.button(EventCode.btnRight, 0)])])
        #expect(result.output == Self.frame([Self.button(EventCode.btnRight, 0)]))
        #expect(result.end == nil)
    }

    @Test func resynchronizeReleasesKeysTheTwinHoldsDown() {
        var engine = Self.engine()
        var output: [InputEvent] = []
        _ = engine.process(Self.frame([Self.button(EventCode.btnLeft, 1), Self.button(EventCode.btnMiddle, 1)]), into: &output)
        _ = engine.process(Self.frame([Self.button(EventCode.btnMiddle, 0)]), into: &output)
        output.removeAll()
        let wasActive = engine.resynchronize(into: &output)
        #expect(!wasActive)
        #expect(output == Self.frame([Self.button(EventCode.btnLeft, 0)]))
        // A second resynchronize has nothing left to release.
        output.removeAll()
        _ = engine.resynchronize(into: &output)
        #expect(output.isEmpty)
    }

    @Test func resynchronizeCancelsTheStrokeAndDoesNotReleaseTheHeldBackRightButton() {
        var engine = Self.engine()
        var output: [InputEvent] = []
        _ = engine.process(Self.frame([Self.button(EventCode.btnRight, 1)]), into: &output)
        let wasActive = engine.resynchronize(into: &output)
        #expect(wasActive)
        #expect(output.isEmpty) // the twin never saw the right press
        #expect(!engine.isStrokeActive)
    }

    @Test func autorepeatDoesNotDuplicateTrackedKeys() {
        var engine = Self.engine()
        var output: [InputEvent] = []
        _ = engine.process(Self.frame([Self.button(EventCode.btnLeft, 1)]), into: &output)
        _ = engine.process(Self.frame([Self.button(EventCode.btnLeft, 2)]), into: &output)
        _ = engine.process(Self.frame([Self.button(EventCode.btnLeft, 1)]), into: &output)
        output.removeAll()
        _ = engine.resynchronize(into: &output)
        #expect(output == Self.frame([Self.button(EventCode.btnLeft, 0)]))
    }

    @Test func replayedClickLeavesNothingPressed() {
        var engine = Self.engine()
        var output: [InputEvent] = []
        _ = engine.process(Self.frame([Self.button(EventCode.btnRight, 1)]), into: &output)
        _ = engine.process(Self.frame([Self.button(EventCode.btnRight, 0)]), into: &output)
        output.removeAll()
        _ = engine.resynchronize(into: &output)
        #expect(output.isEmpty)
    }

    @Test func secondRightDownWithoutUpRestartsTheStroke() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(50, 0)),
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        // The second down restarts the stroke at the current position, so the release is a plain
        // click: a balanced press and release reaches the twin and nothing stays held.
        #expect(result.end == .withoutGesture)
        let rightEvents = result.output.filter { $0.type == EventType.key && $0.code == EventCode.btnRight }.map(\.value)
        #expect(rightEvents == [1, 0])
        #expect(!engine.isStrokeActive)
    }

    @Test func orphanRightUpPassesThrough() {
        var engine = Self.engine()
        let result = Self.run(&engine, [Self.frame([Self.button(EventCode.btnRight, 0)])])
        #expect(result.output == Self.frame([Self.button(EventCode.btnRight, 0)]))
        #expect(result.end == nil)
    }

    @Test func rightDownAndUpInOneFrameReplaysAClick() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1), Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .withoutGesture)
        #expect(!engine.isStrokeActive)
        let rightEvents = result.output.filter { $0.type == EventType.key && $0.code == EventCode.btnRight }.map(\.value)
        #expect(rightEvents == [1, 0])
    }

    @Test func motionInTheReleaseFrameCountsTowardsTheGesture() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(120, 0) + [Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .gesture(Gesture(.right)))
        #expect(!Self.containsRightButton(result.output))
        #expect(result.output.contains { $0.type == EventType.rel && $0.code == EventCode.relX })
    }

    @Test func wheelDuringAStrokeDoesNotChangeTheGesture() {
        var engine = Self.engine()
        let wheel = InputEvent(type: EventType.rel, code: EventCode.relWheel, value: 1)
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(100, 0) + [wheel]),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .gesture(Gesture(.right)))
        #expect(result.output.contains(wheel))
    }

    @Test func leftButtonInterleavedWithAStrokeIsForwarded() {
        var engine = Self.engine()
        let result = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame([Self.button(EventCode.btnLeft, 1)]),
            Self.frame(Self.rel(100, 0)),
            Self.frame([Self.button(EventCode.btnLeft, 0), Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(result.end == .gesture(Gesture(.right)))
        let leftValues = result.output.filter { $0.type == EventType.key && $0.code == EventCode.btnLeft }.map(\.value)
        #expect(leftValues == [1, 0])
        #expect(!Self.containsRightButton(result.output))
    }

    @Test func twoFramesAppendToTheSameOutput() {
        var engine = Self.engine()
        var output: [InputEvent] = []
        _ = engine.process(Self.frame(Self.rel(1, 0)), into: &output)
        _ = engine.process(Self.frame(Self.rel(2, 0)), into: &output)
        #expect(output == Self.frame(Self.rel(1, 0)) + Self.frame(Self.rel(2, 0)))
    }

    @Test func replayedClickCarriesTheTimestampOfTheReleaseFrame() {
        var engine = Self.engine()
        var output: [InputEvent] = []
        _ = engine.process([Self.button(EventCode.btnRight, 1), .synReport(seconds: 100, microseconds: 5)], into: &output)
        let end = engine.process([Self.button(EventCode.btnRight, 0), .synReport(seconds: 100, microseconds: 250)], into: &output)
        #expect(end == .withoutGesture)
        #expect(output == GestureFrameEngine.replayFrames(seconds: 100, microseconds: 250))
        #expect(output.allSatisfy { $0.seconds == 100 && $0.microseconds == 250 })
    }

    @Test func segmentLengthEightyCountsReplaysAtSixtyAndDeliversAtOneTwenty() {
        var shortEngine = Self.engine(segment: 80)
        let shortResult = Self.run(&shortEngine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(60, 0)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(shortResult.end == .withoutGesture)
        #expect(shortResult.output.suffix(4) == GestureFrameEngine.replayFrames()[...])

        var longEngine = Self.engine(segment: 80)
        let longResult = Self.run(&longEngine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(120, 0)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        #expect(longResult.end == .gesture(Gesture(.right)))
    }
    // MARK: Stroke progress (issue #167)

    /// Processes one frame and returns the progress it produced.
    private static func progress(_ engine: inout GestureFrameEngine, _ frame: [InputEvent]) -> StrokeProgress? {
        var output: [InputEvent] = []
        _ = engine.process(frame, into: &output)
        return engine.takeProgress()
    }

    @Test func downReportsPressed() {
        var engine = Self.engine()
        #expect(Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 1)])) == .pressed)
    }

    /// The click radius equals the segment length and the recognizer classifies a direction as soon as
    /// that length is reached, so leaving the radius reports the first direction, not `.visible`.
    @Test func leavingRadiusWithADirectionReportsDirections() {
        var engine = Self.engine()
        _ = Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 1)]))
        #expect(Self.progress(&engine, Self.frame(Self.rel(30, 0))) == .directions(Gesture(.right)))
        // Further motion without a new direction reports nothing.
        #expect(Self.progress(&engine, Self.frame(Self.rel(10, 0))) == nil)
    }

    @Test func newDirectionReportsPrefix() {
        var engine = Self.engine()
        _ = Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 1)]))
        #expect(Self.progress(&engine, Self.frame(Self.rel(100, 0))) == .directions(Gesture(.right)))
        #expect(Self.progress(&engine, Self.frame(Self.rel(0, -100))) == .directions(Gesture(.right, .up)))
    }

    @Test func newStrokeStartsWithEmptyDirections() {
        var engine = Self.engine()
        _ = Self.run(&engine, [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(100, 0)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ])
        _ = Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 1)]))
        #expect(Self.progress(&engine, Self.frame(Self.rel(0, 100))) == .directions(Gesture(.down)))
    }

    @Test func takeProgressClears() {
        var engine = Self.engine()
        _ = Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 1)]))
        #expect(engine.takeProgress() == nil)
    }

    @Test func clickReportsOnlyPressed() {
        var engine = Self.engine()
        #expect(Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 1)])) == .pressed)
        #expect(Self.progress(&engine, Self.frame([Self.button(EventCode.btnRight, 0)])) == nil)
    }

    @Test func progressDoesNotChangeForwardedEvents() {
        let frames = [
            Self.frame([Self.button(EventCode.btnRight, 1)]),
            Self.frame(Self.rel(100, 0)),
            Self.frame(Self.rel(0, 100)),
            Self.frame([Self.button(EventCode.btnRight, 0)]),
        ]
        var withProgress = Self.engine()
        var withoutProgress = Self.engine()
        var outputWith: [InputEvent] = []
        var outputWithout: [InputEvent] = []
        for frame in frames {
            _ = withProgress.process(frame, into: &outputWith)
            _ = withProgress.takeProgress()
            _ = withoutProgress.process(frame, into: &outputWithout)
        }
        #expect(outputWith == outputWithout)
    }
}
