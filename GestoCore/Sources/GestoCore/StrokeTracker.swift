/// Platform-independent stroke state machine: trigger handling, swallow/replay decision and
/// recognizer feeding.
///
/// The platform layer passes every pointer event to `handle(_:)` and acts on the returned
/// `StrokeDecision`. `handle(_:)` is O(1) and does not allocate, except once per recognized
/// gesture in `GestureRecognizer.finish()`.
public struct StrokeTracker: Sendable {
    public let trigger: GestureTrigger
    private var recognizer: GestureRecognizer
    /// Down point of the active stroke. `nil` while idle.
    private var downPoint: GesturePoint?
    /// `true` once the pointer moved at least `minimumSegmentLength` away from `downPoint`.
    /// A stroke that never leaves this radius is a plain click and gets replayed.
    private var hasLeftClickRadius: Bool

    public init(
        trigger: GestureTrigger = .secondaryButtonDrag,
        configuration: RecognizerConfiguration = .default
    ) {
        self.trigger = trigger
        self.recognizer = GestureRecognizer(configuration: configuration)
        self.downPoint = nil
        self.hasLeftClickRadius = false
    }

    /// Recognizer parameters used for every stroke.
    public var configuration: RecognizerConfiguration { recognizer.configuration }

    /// `true` between a trigger down and the matching up (or `cancel()`).
    public var isStrokeActive: Bool { downPoint != nil }

    /// Processes one pointer event and returns what the platform layer must do with it.
    public mutating func handle(_ event: PointerEvent) -> StrokeDecision {
        guard trigger.matches(event) else { return .passThrough }
        let point = event.point
        switch event.phase {
        case .down:
            guard point.x.isFinite, point.y.isFinite else { return .passThrough }
            // A down during an active stroke means the previous up was lost (see issue #9):
            // the old stroke is discarded and a new one starts.
            recognizer.reset()
            downPoint = point
            hasLeftClickRadius = false
            recognizer.append(point)
            return .suppress
        case .dragged:
            guard downPoint != nil else { return .passThrough }
            updateClickRadius(with: point)
            recognizer.append(point)
            return .suppress
        case .up:
            guard let down = downPoint else { return .passThrough }
            updateClickRadius(with: point)
            recognizer.append(point)
            let gesture = recognizer.finish()
            let wasClick = !hasLeftClickRadius
            downPoint = nil
            hasLeftClickRadius = false
            if wasClick { return .replayClick(at: down) }
            // Left the click radius but no gesture: the stroke overflowed `maximumDirections`.
            // Swallow it silently instead of opening a context menu at the start point.
            if gesture.isEmpty { return .suppress }
            return .deliver(gesture)
        }
    }

    /// Discards the active stroke (e.g. after the platform hook was disabled). Following
    /// drag and up events of the trigger pass through until the next down.
    public mutating func cancel() {
        recognizer.reset()
        downPoint = nil
        hasLeftClickRadius = false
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
