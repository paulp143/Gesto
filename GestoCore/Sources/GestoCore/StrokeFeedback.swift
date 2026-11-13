/// Visual feedback for the platform layer, produced by `StrokeTracker.handleWithFeedback(_:)`.
public enum StrokeFeedback: Sendable, Equatable {
    /// Nothing visible changes (pass-through, click inside the radius, non-finite point, replayed click).
    case none
    /// The pointer moved during a stroke that has left the click radius.
    case update(StrokeFeedbackUpdate)
    /// A stroke that may have been visible ended.
    case end(StrokeFeedbackEnd)
}

/// Live state of a stroke after one pointer event.
public struct StrokeFeedbackUpdate: Sendable, Equatable {
    /// `true` only on the event that first left the click radius. The trail starts at `origin`.
    public let isFirst: Bool
    /// Down point of the stroke.
    public let origin: GesturePoint
    /// Current pointer position (always finite).
    public let point: GesturePoint
    /// Set when this event appended a new merged direction; `nil` otherwise and after overflow.
    public let addedDirection: Direction?
    /// `true` once the stroke exceeded `maximumDirections`; it will not deliver a gesture.
    public let isOverflowed: Bool

    public init(
        isFirst: Bool,
        origin: GesturePoint,
        point: GesturePoint,
        addedDirection: Direction?,
        isOverflowed: Bool
    ) {
        self.isFirst = isFirst
        self.origin = origin
        self.point = point
        self.addedDirection = addedDirection
        self.isOverflowed = isOverflowed
    }
}

/// How a visible stroke ended.
public enum StrokeFeedbackEnd: Sendable, Equatable {
    /// The stroke delivered `gesture`.
    case recognized(Gesture)
    /// Overflow on up, lost up (new down) or platform cancel.
    case discarded
}

/// Decision and feedback of one pointer event.
public struct StrokeOutcome: Sendable, Equatable {
    public let decision: StrokeDecision
    public let feedback: StrokeFeedback

    public init(decision: StrokeDecision, feedback: StrokeFeedback) {
        self.decision = decision
        self.feedback = feedback
    }
}
