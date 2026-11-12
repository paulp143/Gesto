/// Collects the raw points of trigger strokes for fixture export (issue #8).
///
/// Fed with every pointer event and the `StrokeDecision` that `StrokeTracker` returned for it.
/// Records only strokes whose up decision is `.deliver` or `.suppress` (overflow); clicks and
/// pass-through events are ignored. Appending does not allocate (buffer reserved once);
/// committing allocates once per stroke.
public struct StrokeRecorder: Sendable {
    /// Memory bounds of a recording.
    public struct Limits: Sendable, Equatable {
        /// Clamped to >= 1.
        public let maximumStrokes: Int
        /// Clamped to >= 2.
        public let maximumPointsPerStroke: Int

        public init(maximumStrokes: Int = 50, maximumPointsPerStroke: Int = 4096) {
            self.maximumStrokes = max(1, maximumStrokes)
            self.maximumPointsPerStroke = max(2, maximumPointsPerStroke)
        }

        public static let `default` = Limits()
    }

    public let limits: Limits
    /// Committed strokes with raw screen points. Never longer than `limits.maximumStrokes`.
    public private(set) var strokes: [[GesturePoint]]
    /// `true` between an accepted trigger down and the matching up or `cancelStroke()`.
    public private(set) var isStrokeActive: Bool

    /// Points of the active stroke. Capacity reserved once in `init`.
    private var current: [GesturePoint]
    /// `true` once the active stroke hit `maximumPointsPerStroke`; it is then discarded on up.
    private var currentExceededLimit: Bool

    public init(limits: Limits = .default) {
        self.limits = limits
        self.strokes = []
        self.strokes.reserveCapacity(limits.maximumStrokes)
        self.current = []
        self.current.reserveCapacity(limits.maximumPointsPerStroke)
        self.isStrokeActive = false
        self.currentExceededLimit = false
    }

    public var strokeCount: Int { strokes.count }
    public var isFull: Bool { strokes.count >= limits.maximumStrokes }

    /// Feeds one event and its decision. Returns `true` only when this event committed a stroke.
    @discardableResult
    public mutating func observe(_ event: PointerEvent, decision: StrokeDecision) -> Bool {
        switch event.phase {
        case .down:
            // Other buttons must not disturb an active stroke.
            guard case .suppress = decision else { return false }
            if isFull {
                isStrokeActive = false
                return false
            }
            current.removeAll(keepingCapacity: true)
            currentExceededLimit = false
            isStrokeActive = true
            append(event.point)
            return false
        case .dragged:
            if isStrokeActive, case .suppress = decision {
                append(event.point)
            }
            return false
        case .up:
            guard isStrokeActive else { return false }
            // The tracker returns `.passThrough` only for events of other buttons; they must not
            // end the active stroke, just like in `.down`.
            if case .passThrough = decision { return false }
            isStrokeActive = false
            defer { current.removeAll(keepingCapacity: true) }
            switch decision {
            case .deliver, .suppress:
                append(event.point)
                guard !currentExceededLimit, current.count >= 2 else { return false }
                // `map` allocates exactly `current.count` elements. `Array(current)` would share
                // the reserved buffer, so every stored stroke would keep its full capacity.
                strokes.append(current.map { $0 })
                return true
            case .passThrough, .replayClick:
                return false
            }
        }
    }

    /// Discards the active stroke. Call wherever `StrokeTracker.cancel()` is called.
    public mutating func cancelStroke() {
        current.removeAll(keepingCapacity: true)
        currentExceededLimit = false
        isStrokeActive = false
    }

    private mutating func append(_ point: GesturePoint) {
        guard point.x.isFinite, point.y.isFinite, point.timestamp.isFinite else { return }
        guard current.count < limits.maximumPointsPerStroke else {
            currentExceededLimit = true
            return
        }
        current.append(point)
    }
}
