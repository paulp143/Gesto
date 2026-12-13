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
            if event.phase == .down, event.button == trigger.button, downPoint != nil {
                let wasVisible = hasLeftClickRadius
                cancel()
                return StrokeOutcome(decision: .passThrough, feedback: wasVisible ? .end(.discarded) : .none)
            }
            return StrokeOutcome(decision: .passThrough, feedback: .none)
        }
        let point = event.point
        switch event.phase {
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
