import Testing
@testable import GestoCore

/// Key and modifier triggers in `StrokeTracker` (issue #281): a held key or modifier set starts a
/// stroke, mouse moves draw it, and releasing ends it. Recorded traces come from `Fixtures`.
@Suite("Stroke tracker key triggers")
struct StrokeTrackerKeyTriggerTests {
    private func point(_ x: Double, _ y: Double, _ t: Double = 0) -> GesturePoint {
        GesturePoint(x: x, y: y, timestamp: t)
    }

    /// The F13 key trigger (evdev and macOS code 105 are used only as test values here).
    private func f13(_ modifiers: PointerModifiers = []) throws -> GestureTrigger {
        GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")), modifiers: modifiers)
    }

    private func keyDown(_ code: UInt16 = 105, _ modifiers: PointerModifiers = [], repeating: Bool = false) -> TriggerKeyInput {
        .keyDown(code: code, modifiers: modifiers, isRepeat: repeating)
    }

    @Test func keyDownStartsAndSuppresses() throws {
        var tracker = StrokeTracker(trigger: try f13())
        let input = keyDown()
        #expect(tracker.wouldBegin(input))
        #expect(tracker.handleKey(input, at: point(10, 10)).decision == .suppress)
        #expect(tracker.isStrokeActive)
        #expect(tracker.isTriggerKeyHeld)
    }

    @Test func autorepeatIsSwallowedAndIgnored() throws {
        var tracker = StrokeTracker(trigger: try f13())
        #expect(tracker.handleKey(keyDown(repeating: true), at: point(0, 0)).decision == .passThrough)
        #expect(!tracker.isStrokeActive)
        _ = tracker.handleKey(keyDown(), at: point(10, 10))
        #expect(!tracker.wouldBegin(keyDown(repeating: true)))
        #expect(tracker.handleKey(keyDown(repeating: true), at: point(10, 10)).decision == .suppress)
        #expect(tracker.isStrokeActive)
    }

    @Test func keyUpInsideClickRadiusReplays() throws {
        var tracker = StrokeTracker(trigger: try f13())
        let start = point(10, 10)
        _ = tracker.handleKey(keyDown(), at: start)
        #expect(tracker.handleKey(.keyUp(code: 105), at: start).decision == .replayClick(at: start))
        #expect(!tracker.isStrokeActive)
        #expect(!tracker.isTriggerKeyHeld)
    }

    @Test func keyUpAfterStrokeDelivers() throws {
        let fixture = try Fixtures.load("right")
        let expected = GestureRecognizer.recognize(fixture.points)
        try #require(!expected.isEmpty)
        var tracker = StrokeTracker(trigger: try f13())
        let points = fixture.points
        _ = tracker.handleKey(keyDown(), at: points[0])
        for trace in points.dropFirst().dropLast() {
            _ = tracker.handleMove(to: trace)
        }
        #expect(tracker.handleKey(.keyUp(code: 105), at: points[points.count - 1]).decision == .deliver(expected))
    }

    @Test func overflowedKeyStrokeIsDiscarded() throws {
        var tracker = StrokeTracker(trigger: try f13())
        _ = tracker.handleKey(keyDown(), at: point(0, 0))
        // Each leg flips direction, so the stroke has more directions than the recognizer allows.
        var last = point(0, 0)
        for leg in 1...20 {
            last = point(leg % 2 == 1 ? 100 : 0, 0)
            _ = tracker.handleMove(to: last)
        }
        let outcome = tracker.handleKey(.keyUp(code: 105), at: last)
        #expect(outcome.decision == .suppress)
        #expect(outcome.feedback == .end(.discarded))
    }

    @Test func wrongModifiersPassThrough() throws {
        var tracker = StrokeTracker(trigger: try f13([.control]))
        #expect(!tracker.wouldBegin(keyDown()))
        #expect(tracker.handleKey(keyDown(), at: point(0, 0)).decision == .passThrough)
        #expect(!tracker.isStrokeActive)
    }

    @Test func mouseDownCancelsAndKeyUpStaysSwallowed() throws {
        var tracker = StrokeTracker(trigger: try f13())
        _ = tracker.handleKey(keyDown(), at: point(0, 0))
        _ = tracker.handleMove(to: point(100, 0))
        let click = tracker.handleWithFeedback(PointerEvent(.down, button: .primary, at: point(100, 0)))
        #expect(click.decision == .passThrough)
        #expect(click.feedback == .end(.discarded))
        #expect(!tracker.isStrokeActive)
        #expect(tracker.isTriggerKeyHeld)
        #expect(tracker.handleKey(.keyUp(code: 105), at: point(100, 0)).decision == .suppress)
    }

    @Test func otherKeyCancels() throws {
        var tracker = StrokeTracker(trigger: try f13())
        _ = tracker.handleKey(keyDown(), at: point(0, 0))
        _ = tracker.handleMove(to: point(100, 0))
        let other = tracker.handleKey(keyDown(30), at: point(100, 0))
        #expect(other.decision == .passThrough)
        #expect(other.feedback == .end(.discarded))
        #expect(!tracker.isStrokeActive)
        #expect(tracker.handleKey(.keyUp(code: 105), at: point(100, 0)).decision == .suppress)
    }

    @Test func nonRepeatDownWhileHeldRestarts() throws {
        var tracker = StrokeTracker(trigger: try f13())
        _ = tracker.handleKey(keyDown(), at: point(0, 0))
        _ = tracker.handleMove(to: point(100, 0))
        let second = tracker.handleKey(keyDown(), at: point(50, 50))
        #expect(second.decision == .suppress)
        #expect(second.feedback == .end(.discarded))
        #expect(tracker.isStrokeActive)
    }

    @Test func movesWithoutStrokePassThrough() throws {
        var tracker = StrokeTracker(trigger: try f13())
        let outcome = tracker.handleMove(to: point(10, 10))
        #expect(outcome.decision == .passThrough)
        #expect(outcome.feedback == .none)
    }

    @Test func modifierTriggerStartsOnExactTransition() throws {
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        var tracker = StrokeTracker(trigger: trigger)
        let start = point(5, 5)
        #expect(tracker.handleKey(.modifiersChanged([.control]), at: start).decision == .passThrough)
        #expect(!tracker.isStrokeActive)
        #expect(tracker.handleKey(.modifiersChanged([.control, .option]), at: start).decision == .passThrough)
        #expect(tracker.isStrokeActive)
    }

    @Test func modifierTriggerDoesNotRestartAfterCancelWhileHeld() throws {
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        var tracker = StrokeTracker(trigger: trigger)
        let start = point(5, 5)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: start)
        _ = tracker.handleWithFeedback(PointerEvent(.down, button: .primary, at: start))
        #expect(!tracker.isStrokeActive)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: start)
        #expect(!tracker.isStrokeActive)
    }

    @Test func partialReleaseContinues() throws {
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        var tracker = StrokeTracker(trigger: trigger)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point(5, 5))
        _ = tracker.handleKey(.modifiersChanged([.control]), at: point(5, 5))
        #expect(tracker.isStrokeActive)
    }

    @Test func fullReleaseDelivers() throws {
        let fixture = try Fixtures.load("right")
        let expected = GestureRecognizer.recognize(fixture.points)
        try #require(!expected.isEmpty)
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        var tracker = StrokeTracker(trigger: trigger)
        let points = fixture.points
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: points[0])
        for trace in points.dropFirst().dropLast() {
            _ = tracker.handleMove(to: trace)
        }
        let release = tracker.handleKey(.modifiersChanged([]), at: points[points.count - 1])
        #expect(release.decision == .deliver(expected))
        #expect(!tracker.isStrokeActive)
    }

    @Test func stillModifierStrokeEndsAsClickDecision() throws {
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        var tracker = StrokeTracker(trigger: trigger)
        let start = point(5, 5)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: start)
        #expect(tracker.handleKey(.modifiersChanged([]), at: start).decision == .replayClick(at: start))
    }

    @Test func addedModifierDoesNotEndStroke() throws {
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        var tracker = StrokeTracker(trigger: trigger)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point(5, 5))
        let added = tracker.handleKey(.modifiersChanged([.control, .option, .shift]), at: point(5, 5))
        #expect(added.decision == .passThrough)
        #expect(tracker.isStrokeActive)
    }

    @Test func wouldBeginMatchesHandleKey() throws {
        let keyInputs: [TriggerKeyInput] = [keyDown(), keyDown(repeating: true), keyDown(30), .keyUp(code: 105)]
        for input in keyInputs {
            var tracker = StrokeTracker(trigger: try f13())
            let would = tracker.wouldBegin(input)
            _ = tracker.handleKey(input, at: point(0, 0))
            #expect(would == tracker.isStrokeActive, "\(input)")
        }
        let modifierInputs: [TriggerKeyInput] = [.modifiersChanged([.control]), .modifiersChanged([.control, .option])]
        for input in modifierInputs {
            var tracker = StrokeTracker(trigger: try #require(GestureTrigger(holding: [.control, .option])))
            let would = tracker.wouldBegin(input)
            _ = tracker.handleKey(input, at: point(0, 0))
            #expect(would == tracker.isStrokeActive, "\(input)")
        }
    }

    @Test func pendingConfigurationAppliesAfterKeyStroke() throws {
        var tracker = StrokeTracker(trigger: try f13())
        _ = tracker.handleKey(keyDown(), at: point(0, 0))
        let other = RecognizerConfiguration(minimumSegmentLength: 40)
        tracker.setConfiguration(other)
        #expect(tracker.configuration == .default)
        _ = tracker.handleKey(.keyUp(code: 105), at: point(0, 0))
        #expect(tracker.configuration == other)
    }

    @Test func buttonTriggerIgnoresKeys() {
        var tracker = StrokeTracker()
        #expect(!tracker.wouldBegin(keyDown()))
        #expect(tracker.handleKey(keyDown(), at: point(0, 0)).decision == .passThrough)
        #expect(!tracker.isStrokeActive)
    }
}
