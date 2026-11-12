/// Converts a stroke of mouse points into a `Gesture` made of the four main directions.
///
/// Usage per stroke: call `append(_:)` for every mouse event, then `finish()` when the stroke
/// ends. Recognition result is only available at the end of the stroke. The recognizer reads
/// no clock and calls no system API, so recorded paths give reproducible results.
public struct GestureRecognizer: Sendable {
    public let configuration: RecognizerConfiguration
    /// Start point of the current segment. `nil` before the first valid point of a stroke.
    private var anchor: GesturePoint?
    /// Merged directions of the current stroke. Never longer than `maximumDirections`.
    /// `finish()` hands this buffer to the returned `Gesture`, so the next stroke allocates
    /// once; appending within a stroke does not allocate.
    private var directions: [Direction]
    /// `true` once the current stroke exceeded `maximumDirections`. The stroke is then
    /// discarded and `finish()` returns `Gesture.empty`.
    public private(set) var isOverflowed: Bool

    public init(configuration: RecognizerConfiguration = .default) {
        self.configuration = configuration
        self.anchor = nil
        self.directions = []
        self.isOverflowed = false
        self.directions.reserveCapacity(configuration.maximumDirections)
    }

    /// `true` once the current stroke has received at least one valid point.
    public var isTracking: Bool { anchor != nil }

    /// Number of merged directions of the current stroke. 0 after overflow, `reset()` and `finish()`.
    public var directionCount: Int { directions.count }

    /// Last merged direction of the current stroke, `nil` if there is none.
    public var lastDirection: Direction? { directions.last }

    /// Feeds one mouse point of the current stroke. O(1), no allocation in the common case.
    /// Points with non-finite coordinates are ignored.
    public mutating func append(_ point: GesturePoint) {
        guard !isOverflowed, point.x.isFinite, point.y.isFinite else { return }
        guard let anchor else {
            self.anchor = point
            return
        }
        let dx = point.x - anchor.x
        let dy = point.y - anchor.y
        guard dx * dx + dy * dy >= configuration.minimumSegmentLengthSquared else { return }

        let direction = Self.classify(
            dx: dx,
            dy: dy,
            previous: directions.last,
            unambiguousRatio: configuration.unambiguousRatio
        )
        if directions.last != direction {
            guard directions.count < configuration.maximumDirections else {
                isOverflowed = true
                directions.removeAll(keepingCapacity: true)
                return
            }
            directions.append(direction)
        }
        self.anchor = point
    }

    /// Ends the stroke, returns the recognized gesture and resets for the next stroke.
    /// A trailing movement shorter than `minimumSegmentLength` is discarded. A stroke with
    /// more than `maximumDirections` directions yields `Gesture.empty`.
    public mutating func finish() -> Gesture {
        let gesture = isOverflowed ? Gesture.empty : Gesture(uncheckedMerged: directions)
        reset()
        return gesture
    }

    /// Discards the current stroke without producing a gesture.
    public mutating func reset() {
        anchor = nil
        isOverflowed = false
        directions.removeAll(keepingCapacity: true)
    }

    /// Recognizes a complete, recorded stroke.
    public static func recognize<Points: Sequence>(
        _ points: Points,
        configuration: RecognizerConfiguration = .default
    ) -> Gesture where Points.Element == GesturePoint {
        var recognizer = GestureRecognizer(configuration: configuration)
        for point in points {
            recognizer.append(point)
        }
        return recognizer.finish()
    }

    /// Classifies a segment vector (screen coordinates, `y` down).
    ///
    /// - Unambiguous horizontal: `|dy| <= |dx| * unambiguousRatio`.
    /// - Unambiguous vertical: `|dx| <= |dy| * unambiguousRatio`.
    /// - Otherwise (near-diagonal): keep `previous` if it is one of the two candidate
    ///   directions, else use the dominant component (ties go horizontal).
    static func classify(dx: Double, dy: Double, previous: Direction?, unambiguousRatio: Double) -> Direction {
        let absX = abs(dx)
        let absY = abs(dy)
        let horizontal: Direction = dx >= 0 ? .right : .left
        let vertical: Direction = dy >= 0 ? .down : .up

        if absY <= absX * unambiguousRatio { return horizontal }
        if absX <= absY * unambiguousRatio { return vertical }
        if let previous, previous == horizontal || previous == vertical { return previous }
        return absX >= absY ? horizontal : vertical
    }
}
