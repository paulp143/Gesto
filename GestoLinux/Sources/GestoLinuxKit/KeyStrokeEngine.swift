import GestoCore

/// Strokes of a key or modifier trigger (issue #282). The stroke is drawn with the relative motion of all mice,
/// because the held key does not move the pointer. The engine does not forward events; the caller forwards them
/// as it does for pointer strokes. Feed it the key events of the trigger and the frames of every mouse.
public struct KeyStrokeEngine: Sendable {
    private var tracker: StrokeTracker
    /// Virtual pointer position of the stroke, in raw counts from the down point. Reset when a stroke starts.
    private var x: Double = 0
    private var y: Double = 0
    /// Motion of the frame being read, applied to the stroke at its SYN_REPORT.
    private var pendingX: Double = 0
    private var pendingY: Double = 0
    private var progress: StrokeProgress?
    private var directions: [Direction] = []
    private var trailThrottle = TrailTickThrottle()
    private var trailTick = false
    private var pressed = false

    public init(tracker: StrokeTracker) {
        self.tracker = tracker
        directions.reserveCapacity(RecognizerConfiguration.defaultMaximumDirections)
    }

    public var isStrokeActive: Bool { tracker.isStrokeActive }

    /// Handles one key or modifier event of the trigger. Returns the end of the stroke, if this event ended it.
    /// A key trigger replays its key on a press without a stroke; a modifier trigger never does.
    public mutating func handle(_ input: TriggerKeyInput, timestamp: Double) -> StrokeEnd? {
        if tracker.wouldBegin(input) {
            x = 0
            y = 0
        }
        let wasActive = tracker.isStrokeActive
        let outcome = tracker.handleKey(input, at: GesturePoint(x: x, y: y, timestamp: timestamp))
        if !wasActive, tracker.isStrokeActive {
            directions.removeAll(keepingCapacity: true)
            trailThrottle.reset()
            progress = .pressed
            pressed = true
        }
        if outcome.feedback != .none {
            applyFeedback(outcome.feedback, timestamp: timestamp)
        }
        // A foreign key interrupts the stroke: it is over now, and the release of the trigger reports nothing more.
        if case .keyDown = input, wasActive, !tracker.isStrokeActive { return .withoutGesture }
        return Self.end(of: outcome, input: input, replays: tracker.trigger.replaysPress)
    }

    /// Reads the frame of one mouse. Relative motion moves the stroke; a button press cancels it.
    /// Returns `.withoutGesture` when a press cancelled a stroke.
    public mutating func observe(_ frame: [InputEvent]) -> StrokeEnd? {
        guard let last = frame.last else { return nil }
        var cancelled = false
        for event in frame {
            guard event.type == EventType.key, (EventCode.btnLeft...EventCode.btnTask).contains(event.code),
                  event.value == 1, tracker.isStrokeActive else {
                if event.type == EventType.rel {
                    if event.code == EventCode.relX { pendingX += Double(event.value) }
                    if event.code == EventCode.relY { pendingY += Double(event.value) }
                }
                continue
            }
            cancelled = true
        }
        if cancelled {
            _ = cancelStroke()
            pendingX = 0
            pendingY = 0
            return .withoutGesture
        }
        applyPendingMotion(timestamp: Double(last.seconds) + Double(last.microseconds) / 1_000_000)
        return nil
    }

    public mutating func setConfiguration(_ configuration: RecognizerConfiguration) {
        tracker.setConfiguration(configuration)
    }

    /// Discards the active stroke (device lost, pause). Returns `true` if a stroke was active.
    public mutating func cancelStroke() -> Bool {
        let wasActive = tracker.isStrokeActive
        tracker.cancel()
        pendingX = 0
        pendingY = 0
        return wasActive
    }

    /// `true` once after a swallowed trigger press (issue #177).
    public mutating func takePressed() -> Bool {
        defer { pressed = false }
        return pressed
    }

    public mutating func takeProgress() -> StrokeProgress? {
        defer { progress = nil }
        return progress
    }

    /// `true` once per coalesced trail tick since the previous call.
    public mutating func takeTrailTick() -> Bool {
        defer { trailTick = false }
        return trailTick
    }

    private mutating func applyPendingMotion(timestamp: Double) {
        guard pendingX != 0 || pendingY != 0 else { return }
        guard tracker.isStrokeActive else {
            pendingX = 0
            pendingY = 0
            return
        }
        x += pendingX
        y += pendingY
        pendingX = 0
        pendingY = 0
        let outcome = tracker.handleMove(to: GesturePoint(x: x, y: y, timestamp: timestamp))
        if tracker.isStrokeVisible, trailThrottle.shouldEmit(at: timestamp) {
            trailTick = true
        }
        if outcome.feedback != .none {
            applyFeedback(outcome.feedback, timestamp: timestamp)
        }
    }

    private mutating func applyFeedback(_ feedback: StrokeFeedback, timestamp: Double) {
        guard case .update(let update) = feedback else { return }
        if update.isFirst { progress = .visible }
        if let direction = update.addedDirection {
            directions.append(direction)
            progress = .directions(Gesture(directions))
        }
    }

    private static func end(of outcome: StrokeOutcome, input: TriggerKeyInput, replays: Bool) -> StrokeEnd? {
        let endsStroke: Bool
        switch input {
        case .keyDown: endsStroke = false
        case .keyUp, .modifiersChanged: endsStroke = true
        }
        guard endsStroke else { return nil }
        switch outcome.decision {
        case .deliver(let gesture):
            return .gesture(gesture)
        case .replayClick:
            return replays ? .replayTriggerKey : .withoutGesture
        case .suppress where outcome.feedback == .end(.discarded):
            return .withoutGesture
        case .suppress, .passThrough:
            return nil
        }
    }
}
