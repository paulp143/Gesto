import Testing
@testable import GestoCore

/// Two triggers at the same time, one stroke at a time (issue #376).
@Suite("Gesture trigger tracker")
struct GestureTriggerTrackerTests {
    private let hold = GestureTrigger(holding: [.control, .option])!
    private let f13 = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!)
    private let f13Down = TriggerKeyInput.keyDown(code: 105, modifiers: [], isRepeat: false)
    private let f13Repeat = TriggerKeyInput.keyDown(code: 105, modifiers: [], isRepeat: true)
    private let f13Up = TriggerKeyInput.keyUp(code: 105)

    private func point(_ y: Double = 100) -> GesturePoint {
        GesturePoint(x: 100, y: y, timestamp: (y - 100) / 2500)
    }

    private func pointer(
        _ phase: PointerEvent.Phase, _ button: PointerButton = .secondary, y: Double = 100, _ modifiers: PointerModifiers = []
    ) -> PointerEvent {
        PointerEvent(phase, button: button, at: point(y), modifiers: modifiers)
    }

    private func makeTracker(_ first: GestureTrigger = .secondaryButtonDrag, _ second: GestureTrigger?) -> GestureTriggerTracker {
        GestureTriggerTracker(triggers: GestureTriggers(first, second: second))
    }

    private func drawWithMoves(_ tracker: inout GestureTriggerTracker) {
        for step in 1..<10 { _ = tracker.handleMove(to: point(100 + Double(step) * 20)) }
    }

    /// Draws ↓ with `button` and returns the outcome of the release.
    private func drawDown(
        _ tracker: inout GestureTriggerTracker, _ button: PointerButton, _ modifiers: PointerModifiers = []
    ) -> StrokeOutcome {
        _ = tracker.handleWithFeedback(pointer(.down, button, modifiers))
        for step in 1..<10 { _ = tracker.handleWithFeedback(pointer(.dragged, button, y: 100 + Double(step) * 20, modifiers)) }
        return tracker.handleWithFeedback(pointer(.up, button, y: 300, modifiers))
    }

    @Test func bothTriggersDeliverInTurn() {
        var tracker = makeTracker(.secondaryButtonDrag, hold)
        #expect(drawDown(&tracker, .secondary).decision == .deliver(Gesture(.down)))
        #expect(tracker.strokeTrigger == .secondaryButtonDrag)

        #expect(tracker.wouldBegin(.modifiersChanged([.control, .option])))
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        #expect(tracker.isKeyStrokeActive)
        #expect(tracker.strokeTrigger == hold)
        drawWithMoves(&tracker)
        #expect(tracker.isStrokeVisible)
        #expect(tracker.handleKey(.modifiersChanged([]), at: point(300)).decision == .deliver(Gesture(.down)))

        #expect(drawDown(&tracker, .secondary).decision == .deliver(Gesture(.down)))
    }

    @Test func withoutASecondTriggerItBehavesLikeTheStrokeTracker() {
        for trigger in [GestureTrigger.secondaryButtonDrag, .optionPrimaryButtonDrag, f13, hold] {
            var single = StrokeTracker(trigger: trigger)
            var pair = makeTracker(trigger, nil)
            let events = [pointer(.down), pointer(.dragged, y: 160), pointer(.down, .primary, [.option]), pointer(.up, y: 200)]
            let keys: [TriggerKeyInput] = [
                f13Down, f13Repeat, .modifiersChanged([.control]), .modifiersChanged([.control, .option]), f13Up, .modifiersChanged([]),
            ]
            for event in events {
                let actual = pair.handleWithFeedback(event)
                let expected = single.handleWithFeedback(event)
                #expect(actual == expected)
            }
            for key in keys {
                #expect(pair.wouldBegin(key) == single.wouldBegin(key))
                let actual = pair.handleKey(key, at: point())
                let expected = single.handleKey(key, at: point())
                #expect(actual == expected)
                let actualMove = pair.handleMove(to: point(180))
                let expectedMove = single.handleMove(to: point(180))
                #expect(actualMove == expectedMove)
            }
            #expect(pair.isStrokeActive == single.isStrokeActive)
            #expect(pair.strokeTrigger == trigger)
        }
    }

    @Test func aTriggerButtonReplacesAModifierStroke() {
        var tracker = makeTracker(.secondaryButtonDrag, hold)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        drawWithMoves(&tracker)
        let down = tracker.handleWithFeedback(pointer(.down, .secondary, [.control, .option]))
        #expect(down.decision == .suppress)
        #expect(down.feedback == .end(.discarded))
        #expect(tracker.strokeTrigger == .secondaryButtonDrag)
        #expect(!tracker.isKeyStrokeActive)
        #expect(tracker.handleWithFeedback(pointer(.up, .secondary, [.control, .option])).decision == .replayClick(at: point()))
        // ⌃⌥ is still held: it starts again only after a full release.
        #expect(!tracker.wouldBegin(.modifiersChanged([.control, .option])))
        _ = tracker.handleKey(.modifiersChanged([.control]), at: point())
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        #expect(!tracker.isStrokeActive)
        _ = tracker.handleKey(.modifiersChanged([]), at: point())
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        #expect(tracker.isStrokeActive)
    }

    @Test func releasingAnExtraModifierAfterAMouseStrokeStartsNothing() {
        let all: PointerModifiers = [.control, .option, .command]
        var tracker = makeTracker(.secondaryButtonDrag, hold)
        _ = tracker.handleKey(.modifiersChanged(all), at: point())
        _ = drawDown(&tracker, .secondary, all)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        #expect(!tracker.isStrokeActive)
    }

    @Test func modifiersDuringAMouseStrokeDoNothing() {
        var tracker = makeTracker(.secondaryButtonDrag, hold)
        _ = tracker.handleWithFeedback(pointer(.down))
        #expect(!tracker.wouldBegin(.modifiersChanged([.control, .option])))
        #expect(tracker.handleKey(.modifiersChanged([.control, .option]), at: point()).decision == .passThrough)
        #expect(tracker.strokeTrigger == .secondaryButtonDrag)
        _ = tracker.handleKey(.modifiersChanged([]), at: point())
        #expect(tracker.handleWithFeedback(pointer(.up)).decision == .replayClick(at: point()))
        #expect(tracker.wouldBegin(.modifiersChanged([.control, .option])))
    }

    @Test func theTriggerWithModifiersWinsOverThePlainButton() {
        let optionRight = GestureTrigger(button: .secondary, modifiers: [.option])!
        for triggers in [GestureTriggers(.secondaryButtonDrag, second: optionRight), GestureTriggers(optionRight, second: .secondaryButtonDrag)] {
            var tracker = GestureTriggerTracker(triggers: triggers)
            #expect(tracker.handleWithFeedback(pointer(.down, .secondary, [.option])).decision == .suppress)
            #expect(tracker.strokeTrigger == optionRight)
            #expect(tracker.handleWithFeedback(pointer(.up, .secondary, [.option])).decision == .replayClick(at: point()))
            _ = tracker.handleWithFeedback(pointer(.down))
            #expect(tracker.strokeTrigger == .secondaryButtonDrag)
        }
    }

    @Test func aTriggerKeyDuringAMouseStrokeReachesTheApp() {
        var tracker = makeTracker(.secondaryButtonDrag, f13)
        _ = tracker.handleWithFeedback(pointer(.down))
        #expect(!tracker.wouldBegin(f13Down))
        #expect(tracker.handleKey(f13Down, at: point()).decision == .passThrough)
        #expect(tracker.handleKey(f13Repeat, at: point()).decision == .passThrough)
        #expect(tracker.handleKey(f13Up, at: point()).decision == .passThrough)
        #expect(tracker.handleWithFeedback(pointer(.up)).decision == .replayClick(at: point()))
    }

    @Test func theKeyOfAReplacedStrokeStaysSwallowed() {
        var tracker = makeTracker(.secondaryButtonDrag, f13)
        _ = tracker.handleKey(f13Down, at: point())
        _ = tracker.handleWithFeedback(pointer(.down))
        #expect(tracker.handleKey(f13Repeat, at: point()).decision == .suppress)
        // A second plain down without an up means the up was lost; the app has not seen the first down.
        #expect(tracker.handleKey(f13Down, at: point()).decision == .suppress)
        #expect(tracker.handleKey(f13Up, at: point()).decision == .suppress)
        #expect(tracker.isStrokeActive)
        #expect(tracker.handleWithFeedback(pointer(.up)).decision == .replayClick(at: point()))
    }

    @Test func aKeyReplacesAModifierStroke() {
        let controlOptionF13 = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!, modifiers: [.control, .option])
        var tracker = makeTracker(hold, controlOptionF13)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        let down = TriggerKeyInput.keyDown(code: 105, modifiers: [.control, .option], isRepeat: false)
        #expect(tracker.wouldBegin(down))
        #expect(tracker.handleKey(down, at: point()).decision == .suppress)
        #expect(tracker.strokeTrigger == controlOptionF13)
        #expect(tracker.handleKey(f13Up, at: point()).decision == .replayClick(at: point()))
    }

    @Test func anotherButtonOrKeyCancelsAModifierStroke() {
        var tracker = makeTracker(.secondaryButtonDrag, hold)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        #expect(tracker.handleWithFeedback(pointer(.down, .middle)).decision == .passThrough)
        #expect(!tracker.isStrokeActive)

        _ = tracker.handleKey(.modifiersChanged([]), at: point())
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        _ = tracker.handleKey(.keyDown(code: 0, modifiers: [.control, .option], isRepeat: false), at: point())
        #expect(!tracker.isStrokeActive)
    }

    @Test func aSecondTriggerButtonReplacesTheFirstButtonStroke() {
        var tracker = makeTracker(.secondaryButtonDrag, .middleButtonDrag)
        _ = tracker.handleWithFeedback(pointer(.down))
        _ = tracker.handleWithFeedback(pointer(.down, .middle))
        #expect(tracker.strokeTrigger == .middleButtonDrag)
        // The old button's release and drags no longer belong to a stroke.
        #expect(tracker.handleWithFeedback(pointer(.up)).decision == .passThrough)
        #expect(tracker.handleWithFeedback(pointer(.up, .middle)).decision == .replayClick(at: point()))
        #expect(tracker.handleWithFeedback(pointer(.dragged, .middle)).decision == .passThrough)
    }

    @Test func cancelEndsTheStrokeAndTheWaitForRelease() {
        var tracker = makeTracker(.secondaryButtonDrag, hold)
        _ = tracker.handleWithFeedback(pointer(.down, .secondary, [.control, .option]))
        tracker.cancel()
        #expect(!tracker.isStrokeActive)
        #expect(!tracker.isStrokeVisible)
        #expect(tracker.handleMove(to: point(200)).feedback == .none)
        _ = tracker.handleKey(.modifiersChanged([.control, .option]), at: point())
        #expect(tracker.isStrokeActive)
    }

    @Test func aLostKeyReleaseDoesNotHideTheOtherTriggersGesture() {
        let controlF13 = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!, modifiers: [.control])
        var tracker = makeTracker(f13, controlF13)
        _ = tracker.handleKey(f13Down, at: point())
        // The release of F13 is lost; ⌃F13 starts a new stroke.
        _ = tracker.handleKey(.keyDown(code: 105, modifiers: [.control], isRepeat: false), at: point())
        drawWithMoves(&tracker)
        #expect(tracker.handleKey(f13Up, at: point(300)).decision == .deliver(Gesture(.down)))
        #expect(tracker.strokeTrigger == controlF13)
    }

    @Test func theConfigurationAppliesToBoth() {
        var tracker = makeTracker(.secondaryButtonDrag, .middleButtonDrag)
        var settings = GestoSettings.default
        settings.setDirectionTolerance(60)
        tracker.setConfiguration(settings.recognizerConfiguration)
        #expect(tracker.configuration == settings.recognizerConfiguration)
        _ = tracker.handleWithFeedback(pointer(.down, .middle))
        #expect(tracker.handleWithFeedback(pointer(.up, .middle, y: 150)).decision == .replayClick(at: point()))
    }
}
