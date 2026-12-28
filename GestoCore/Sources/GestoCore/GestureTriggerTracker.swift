/// Runs one or two triggers with at most one stroke at a time (issue #376).
///
/// Without a second trigger every call goes straight to the first `StrokeTracker`. With two, a trigger press
/// replaces the other trigger's stroke, keys and modifiers do nothing during a button stroke, and a modifier trigger
/// that was held during another stroke starts again only after its modifiers were released. Every call is O(1) and
/// does not allocate, except once per recognized gesture; the trackers are always changed in place.
public struct GestureTriggerTracker: Sendable {
    public let triggers: GestureTriggers
    /// Trigger of the current stroke, or of the last one. The platform replays a swallowed press with it.
    public private(set) var strokeTrigger: GestureTrigger
    private var first: Lane
    private var second: Lane?

    public init(triggers: GestureTriggers, configuration: RecognizerConfiguration = .default) {
        self.triggers = triggers
        strokeTrigger = triggers.first
        first = Lane(tracker: StrokeTracker(trigger: triggers.first, configuration: configuration))
        second = triggers.second.map { Lane(tracker: StrokeTracker(trigger: $0, configuration: configuration)) }
    }

    public var configuration: RecognizerConfiguration { first.tracker.configuration }

    /// Changes the recognizer parameters of both triggers; an active stroke keeps its own (issue #177).
    public mutating func setConfiguration(_ configuration: RecognizerConfiguration) {
        first.tracker.setConfiguration(configuration)
        second?.tracker.setConfiguration(configuration)
    }

    public var isStrokeActive: Bool { first.isActive || (second?.isActive ?? false) }

    /// `true` once the active stroke has left the click radius.
    public var isStrokeVisible: Bool { first.tracker.isStrokeVisible || (second?.tracker.isStrokeVisible ?? false) }

    /// `true` while a key or modifier trigger draws, so the platform must report pointer moves.
    public var isKeyStrokeActive: Bool {
        (first.isActive && triggers.first.isKeyTrigger) || (second.map { $0.isActive && $0.tracker.trigger.isKeyTrigger } ?? false)
    }

    /// `true` if `event` is a press of one of the triggers.
    public func wouldBegin(_ event: PointerEvent) -> Bool {
        event.phase == .down && slot(for: event) != nil
    }

    /// `true` if `handleKey(_:at:)` would start a stroke for `input`.
    public func wouldBegin(_ input: TriggerKeyInput) -> Bool {
        guard let second else { return first.tracker.wouldBegin(input) }
        if case .modifiersChanged = input {
            return first.wouldBeginHolding(input, otherIsActive: second.isActive)
                || second.wouldBeginHolding(input, otherIsActive: first.isActive)
        }
        return !isButtonStrokeActive && keySlot(for: input) != nil
    }

    public mutating func handleWithFeedback(_ event: PointerEvent) -> StrokeOutcome {
        guard second != nil else { return first.tracker.handleWithFeedback(event) }
        guard event.phase == .down else {
            if first.isActive { return first.tracker.handleWithFeedback(event) }
            return second?.tracker.handleWithFeedback(event) ?? Self.ignored
        }
        if let slot = slot(for: event) {
            return begin(slot, holding: event.modifiers) { $0.handleWithFeedback(event) }
        }
        // Not a trigger press: it cancels a key stroke, or a button stroke whose release was lost.
        let firstOutcome = first.tracker.handleWithFeedback(event)
        return Self.merged(firstOutcome, second?.tracker.handleWithFeedback(event) ?? Self.ignored)
    }

    /// Feeds a key event or a modifier change to both triggers.
    public mutating func handleKey(_ input: TriggerKeyInput, at point: GesturePoint) -> StrokeOutcome {
        guard second != nil else { return first.tracker.handleKey(input, at: point) }
        switch input {
        case .modifiersChanged(let now):
            return handleModifiers(now, at: point)
        case .keyDown(_, let modifiers, _):
            if let slot = keySlot(for: input) {
                if isButtonStrokeActive {
                    // The app gets the key, unless it never saw the down of a press that is still held.
                    return StrokeOutcome(decision: isTriggerKeyHeld(slot) ? .suppress : .passThrough, feedback: .none)
                }
                return begin(slot, holding: modifiers) { $0.handleKey(input, at: point) }
            }
        case .keyUp:
            break
        }
        let firstOutcome = first.tracker.handleKey(input, at: point)
        return Self.merged(firstOutcome, second?.tracker.handleKey(input, at: point) ?? Self.ignored)
    }

    /// Pointer move while a key or modifier trigger is held. Always a pass-through; extends the active stroke.
    public mutating func handleMove(to point: GesturePoint) -> StrokeOutcome {
        if second == nil || first.isActive { return first.tracker.handleMove(to: point) }
        return second?.tracker.handleMove(to: point) ?? Self.ignored
    }

    /// Discards the active stroke. The release of a swallowed key stays swallowed.
    public mutating func cancel() {
        first.cancel()
        second?.cancel()
    }

    // MARK: - Arbitration

    private enum Slot {
        case first, second
    }

    private static let ignored = StrokeOutcome(decision: .passThrough, feedback: .none)

    private var isButtonStrokeActive: Bool { isStrokeActive && !isKeyStrokeActive }

    /// The trigger whose press `event` is. If both match, the one that names its modifiers wins.
    private func slot(for event: PointerEvent) -> Slot? {
        let matchesFirst = triggers.first.matches(event)
        guard let secondTrigger = triggers.second, secondTrigger.matches(event) else { return matchesFirst ? .first : nil }
        return matchesFirst && triggers.first.requiredModifiers != nil ? .first : .second
    }

    /// The key trigger whose press `input` is.
    private func keySlot(for input: TriggerKeyInput) -> Slot? {
        if first.tracker.wouldBegin(input) { return .first }
        return second?.tracker.wouldBegin(input) == true ? .second : nil
    }

    private func isTriggerKeyHeld(_ slot: Slot) -> Bool {
        switch slot {
        case .first: first.tracker.isTriggerKeyHeld
        case .second: second?.tracker.isTriggerKeyHeld ?? false
        }
    }

    /// Starts a stroke of `slot` after discarding the other trigger's stroke.
    private mutating func begin(
        _ slot: Slot, holding modifiers: PointerModifiers, _ feed: (inout StrokeTracker) -> StrokeOutcome
    ) -> StrokeOutcome {
        let discardedVisibleStroke: Bool
        let outcome: StrokeOutcome
        switch slot {
        case .first:
            discardedVisibleStroke = second?.yield(holding: modifiers) ?? false
            strokeTrigger = triggers.first
            outcome = first.feed(feed)
        case .second:
            discardedVisibleStroke = first.yield(holding: modifiers)
            strokeTrigger = triggers.second ?? triggers.first
            outcome = second?.feed(feed) ?? Self.ignored
        }
        guard discardedVisibleStroke, outcome.feedback == .none else { return outcome }
        return StrokeOutcome(decision: outcome.decision, feedback: .end(.discarded))
    }

    private mutating func handleModifiers(_ now: PointerModifiers, at point: GesturePoint) -> StrokeOutcome {
        // Read before either trigger changes, so one event never ends one stroke and starts the other.
        let firstWasActive = first.isActive
        let secondWasActive = second?.isActive ?? false
        let firstOutcome = first.handleModifiers(now, at: point, otherIsActive: secondWasActive)
        let secondOutcome = second?.handleModifiers(now, at: point, otherIsActive: firstWasActive) ?? Self.ignored
        if !firstWasActive, first.isActive { strokeTrigger = triggers.first }
        if !secondWasActive, second?.isActive == true { strokeTrigger = triggers.second ?? triggers.first }
        return Self.merged(firstOutcome, secondOutcome)
    }

    /// At most one stroke answers. A key hold whose release was lost may answer with `.suppress` as well; the
    /// result of the other trigger's stroke wins then.
    private static func merged(_ first: StrokeOutcome, _ second: StrokeOutcome) -> StrokeOutcome {
        StrokeOutcome(
            decision: first.decision == .passThrough || (first.decision == .suppress && second.decision != .passThrough)
                ? second.decision : first.decision,
            feedback: first.feedback == .none ? second.feedback : first.feedback
        )
    }

    /// One trigger with its stroke.
    private struct Lane: Sendable {
        var tracker: StrokeTracker
        /// Modifier triggers: held during another stroke, so they must be released before they can start one.
        var waitsForRelease = false

        init(tracker: StrokeTracker) {
            self.tracker = tracker
        }

        var isActive: Bool { tracker.isStrokeActive }

        private var isModifierTrigger: Bool {
            if case .modifiers = tracker.trigger.input { true } else { false }
        }

        mutating func feed(_ body: (inout StrokeTracker) -> StrokeOutcome) -> StrokeOutcome {
            body(&tracker)
        }

        mutating func cancel() {
            tracker.cancel()
            waitsForRelease = false
        }

        /// Gives way to a stroke of the other trigger. `true` if a visible stroke was discarded.
        mutating func yield(holding modifiers: PointerModifiers) -> Bool {
            let wasVisible = tracker.isStrokeVisible
            tracker.cancel()
            waitsForRelease = isHeld(in: modifiers)
            return wasVisible
        }

        func wouldBeginHolding(_ input: TriggerKeyInput, otherIsActive: Bool) -> Bool {
            !otherIsActive && !waitsForRelease && tracker.wouldBegin(input)
        }

        mutating func handleModifiers(_ now: PointerModifiers, at point: GesturePoint, otherIsActive: Bool) -> StrokeOutcome {
            guard isModifierTrigger else { return GestureTriggerTracker.ignored }
            if !isActive, otherIsActive || waitsForRelease {
                tracker.noteModifiers(now)
                waitsForRelease = isHeld(in: now)
                return GestureTriggerTracker.ignored
            }
            return tracker.handleKey(.modifiersChanged(now), at: point)
        }

        /// `true` if this is a modifier trigger and at least one of its modifiers is in `modifiers`.
        private func isHeld(in modifiers: PointerModifiers) -> Bool {
            isModifierTrigger && !modifiers.isDisjoint(with: tracker.trigger.modifiers)
        }
    }
}
