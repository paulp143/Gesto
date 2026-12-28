/// Platform-independent stroke state machine: trigger handling, swallow/replay decision and
/// recognizer feeding.
///
/// The platform layer passes every pointer event to `handle(_:)` (or `handleWithFeedback(_:)`
/// for live feedback) and acts on the returned `StrokeDecision`. `handle(_:)` is O(1) and does
/// not allocate, except once per recognized gesture in `GestureRecognizer.finish()`.
public struct StrokeTracker: Sendable {
    public let trigger: GestureTrigger
    private var recognizer: GestureRecognizer
    /// Down point of the active stroke. `nil` while idle.
    private var downPoint: GesturePoint?
    /// `true` once the pointer moved at least `minimumSegmentLength` away from `downPoint`.
    /// A stroke that never leaves this radius is a plain click and gets replayed.
    private var hasLeftClickRadius: Bool
    /// Configuration set while a stroke was active (issue #177). Applied when that stroke ends, is
    /// cancelled or replaced by a new down, so the active stroke keeps its click radius.
    private var pendingConfiguration: RecognizerConfiguration?
    /// Key triggers: the trigger key (or, for modifier triggers, the whole modifier set) is held. Set at the
    /// down, cleared at the up. Survives `cancel()`, so the swallowed up of a cancelled stroke is recognized.
    private var keyHeld = false
    /// Modifier triggers: the modifier set of the last `modifiersChanged`, to detect the transition into the trigger.
    private var lastModifiers: PointerModifiers = []

    public init(
        trigger: GestureTrigger = .secondaryButtonDrag,
        configuration: RecognizerConfiguration = .default
    ) {
        self.trigger = trigger
        self.recognizer = GestureRecognizer(configuration: configuration)
        self.downPoint = nil
        self.hasLeftClickRadius = false
        self.pendingConfiguration = nil
    }

    /// Recognizer parameters used for every stroke.
    public var configuration: RecognizerConfiguration { recognizer.configuration }

    /// Changes the recognizer parameters (issue #177). While idle the new value applies at once. During
    /// a stroke it applies when the stroke ends, is cancelled or is replaced by a new down, so the
    /// active stroke keeps its click radius. Setting the current value clears a pending change.
    public mutating func setConfiguration(_ configuration: RecognizerConfiguration) {
        if downPoint == nil {
            if configuration != recognizer.configuration {
                recognizer = GestureRecognizer(configuration: configuration)
            }
            pendingConfiguration = nil
            return
        }
        pendingConfiguration = configuration == recognizer.configuration ? nil : configuration
    }

    /// Makes a configuration that waited for the end of a stroke the current one. One optional check;
    /// only called at the start and the end of a stroke, never per drag event.
    private mutating func applyPendingConfiguration() {
        guard let pending = pendingConfiguration else { return }
        recognizer = GestureRecognizer(configuration: pending)
        pendingConfiguration = nil
    }

    /// `true` between a trigger down and the matching up (or `cancel()`).
    public var isStrokeActive: Bool { downPoint != nil }

    /// `true` once the active stroke has left the click radius, so the user can see it (feedback shown).
    public var isStrokeVisible: Bool { downPoint != nil && hasLeftClickRadius }

    /// Processes one pointer event and returns what the platform layer must do with it.
    public mutating func handle(_ event: PointerEvent) -> StrokeDecision {
        handleWithFeedback(event).decision
    }

    /// Like `handle(_:)`, and also returns the visible feedback for the same event. Costs O(1)
    /// and does not allocate.
    public mutating func handleWithFeedback(_ event: PointerEvent) -> StrokeOutcome {
        guard trigger.matches(event) else {
            // A down of the trigger's button without its modifiers while a stroke is active means the up of that
            // stroke was lost (issue #260). The stale stroke is discarded, so it cannot linger until the next press.
            // A key trigger is interrupted by any button down (issue #281).
            if event.phase == .down, trigger.isKeyTrigger || event.button == trigger.button {
                return cancelForInterruption()
            }
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        }
        return process(event.phase, at: event.point)
    }

    /// Feeds a key event to a key trigger, or a modifier change to a modifier trigger (issue #281). Button
    /// triggers ignore every key event. O(1) and no allocation.
    public mutating func handleKey(_ input: TriggerKeyInput, at point: GesturePoint) -> StrokeOutcome {
        switch trigger.input {
        case .button:
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        case .key(let key):
            return handleKeyTrigger(key, input, at: point)
        case .modifiers:
            if case .modifiersChanged(let now) = input {
                return handleModifierChange(now, at: point)
            }
            if case .keyDown = input {
                return cancelForInterruption()
            }
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        }
    }

    /// Pointer move while a key trigger is held (the platform reports moves without buttons, issue #281).
    /// The decision is always `.passThrough`; the move extends the stroke and returns its feedback.
    public mutating func handleMove(to point: GesturePoint) -> StrokeOutcome {
        guard trigger.isKeyTrigger, downPoint != nil else {
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        }
        let outcome = process(.dragged, at: point)
        return StrokeOutcome(decision: .passThrough, feedback: outcome.feedback)
    }

    /// `true` if `handleKey(_:at:)` would start a stroke for `input` (for the block check before starting).
    /// Reads only the trigger and the held state, so it is O(1).
    public func wouldBegin(_ input: TriggerKeyInput) -> Bool {
        switch (trigger.input, input) {
        case (.key(let key), .keyDown(let code, let modifiers, let isRepeat)):
            return !isRepeat && code == key.code && modifiers == trigger.modifiers
        case (.modifiers, .modifiersChanged(let now)):
            return downPoint == nil && now == trigger.modifiers && lastModifiers != trigger.modifiers
        default:
            return false
        }
    }

    /// Records the held modifiers without starting a stroke, while another trigger owns the input (issue #376).
    mutating func noteModifiers(_ now: PointerModifiers) {
        lastModifiers = now
    }

    /// `true` from the swallowed trigger key down (or the modifier start) until its up or `cancel()`.
    public var isTriggerKeyHeld: Bool { keyHeld }

    /// Stroke logic shared by pointer and key events. The caller has checked that the event belongs to the trigger.
    private mutating func process(_ phase: PointerEvent.Phase, at point: GesturePoint) -> StrokeOutcome {
        switch phase {
        case .down:
            guard point.x.isFinite, point.y.isFinite else {
                return StrokeOutcome(decision: .passThrough, feedback: .none)
            }
            // A down during an active stroke means the previous up was lost (see issue #9):
            // the old stroke is discarded and a new one starts.
            let endsVisible = downPoint != nil && hasLeftClickRadius
            applyPendingConfiguration()
            recognizer.reset()
            downPoint = point
            hasLeftClickRadius = false
            recognizer.append(point)
            return StrokeOutcome(
                decision: .suppress,
                feedback: endsVisible ? .end(.discarded) : .none
            )
        case .dragged:
            guard let down = downPoint else { return StrokeOutcome(decision: .passThrough, feedback: .none) }
            let wasVisible = hasLeftClickRadius
            let directionsBefore = recognizer.directionCount
            updateClickRadius(with: point)
            recognizer.append(point)
            guard hasLeftClickRadius, point.x.isFinite, point.y.isFinite else {
                return StrokeOutcome(decision: .suppress, feedback: .none)
            }
            let added = recognizer.directionCount > directionsBefore ? recognizer.lastDirection : nil
            let update = StrokeFeedbackUpdate(
                isFirst: !wasVisible,
                origin: down,
                point: point,
                addedDirection: recognizer.isOverflowed ? nil : added,
                isOverflowed: recognizer.isOverflowed
            )
            return StrokeOutcome(decision: .suppress, feedback: .update(update))
        case .up:
            guard let down = downPoint else { return StrokeOutcome(decision: .passThrough, feedback: .none) }
            updateClickRadius(with: point)
            recognizer.append(point)
            let gesture = recognizer.finish()
            let wasClick = !hasLeftClickRadius
            downPoint = nil
            hasLeftClickRadius = false
            applyPendingConfiguration()
            if wasClick {
                return StrokeOutcome(decision: .replayClick(at: down), feedback: .none)
            }
            // Left the click radius but no gesture: the stroke overflowed `maximumDirections`.
            // Swallow it silently instead of opening a context menu at the start point.
            if gesture.isEmpty {
                return StrokeOutcome(decision: .suppress, feedback: .end(.discarded))
            }
            return StrokeOutcome(decision: .deliver(gesture), feedback: .end(.recognized(gesture)))
        }
    }

    /// Key trigger: a down of the trigger key starts, its repeats are swallowed, its up ends. Any other key
    /// down interrupts a stroke in progress.
    private mutating func handleKeyTrigger(_ key: TriggerKey, _ input: TriggerKeyInput, at point: GesturePoint) -> StrokeOutcome {
        switch input {
        case .keyDown(let code, let modifiers, let isRepeat):
            guard code == key.code, modifiers == trigger.modifiers else {
                return cancelForInterruption()
            }
            if isRepeat {
                return StrokeOutcome(decision: keyHeld ? .suppress : .passThrough, feedback: .none)
            }
            keyHeld = true
            let outcome = process(.down, at: point)
            return outcome
        case .keyUp(let code):
            guard code == key.code, keyHeld else {
                return StrokeOutcome(decision: .passThrough, feedback: .none)
            }
            keyHeld = false
            guard downPoint != nil else { return StrokeOutcome(decision: .suppress, feedback: .none) }
            return process(.up, at: point)
        case .modifiersChanged:
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        }
    }

    /// Modifier trigger: the stroke starts on the transition into exactly the trigger set and ends once none of
    /// its modifiers is held. The modifier event itself is always forwarded (`StrokeTracker` never suppresses it).
    private mutating func handleModifierChange(_ now: PointerModifiers, at point: GesturePoint) -> StrokeOutcome {
        let before = lastModifiers
        lastModifiers = now
        let required = trigger.modifiers
        if downPoint == nil {
            guard now == required, before != required else {
                return StrokeOutcome(decision: .passThrough, feedback: .none)
            }
            keyHeld = true
            let started = process(.down, at: point)
            return StrokeOutcome(decision: .passThrough, feedback: started.feedback)
        }
        guard now.isDisjoint(with: required) else {
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        }
        keyHeld = false
        return process(.up, at: point)
    }

    /// Ends an active stroke because another key or a button went down. The trigger's held state is kept, so its
    /// up is still swallowed. Returns a pass-through with the discard feedback if the stroke was visible.
    private mutating func cancelForInterruption() -> StrokeOutcome {
        guard downPoint != nil else { return StrokeOutcome(decision: .passThrough, feedback: .none) }
        let wasVisible = hasLeftClickRadius
        cancel()
        return StrokeOutcome(decision: .passThrough, feedback: wasVisible ? .end(.discarded) : .none)
    }

    /// Discards the active stroke (e.g. after the platform hook was disabled). Following
    /// drag and up events of the trigger pass through until the next down. Applies a pending
    /// configuration (issue #177).
    public mutating func cancel() {
        recognizer.reset()
        downPoint = nil
        hasLeftClickRadius = false
        applyPendingConfiguration()
    }

    /// Sets `hasLeftClickRadius` once `point` is at least `minimumSegmentLength` away from
    /// `downPoint`. Uses the same inclusive threshold as `GestureRecognizer.append(_:)`.
    private mutating func updateClickRadius(with point: GesturePoint) {
        guard !hasLeftClickRadius, let down = downPoint, point.x.isFinite, point.y.isFinite else { return }
        let dx = point.x - down.x
        let dy = point.y - down.y
        if dx * dx + dy * dy >= recognizer.configuration.minimumSegmentLengthSquared {
            hasLeftClickRadius = true
        }
    }
}
