/// Bounded, decimated point buffer for drawing a stroke trail. No allocation after `init`.
///
/// Points closer than the active minimum distance are dropped. When the buffer is full it keeps
/// every second point and doubles the minimum distance, so the shape of a long stroke survives
/// with bounded memory and amortized O(1) appends.
public struct StrokeTrail: Sendable {
    public static let defaultMaximumPoints = 512
    public static let defaultMinimumDistance: Double = 3

    /// Clamped to at least 4 and rounded down to an even number.
    public let maximumPoints: Int
    /// Clamped to at least 0; a non-finite value falls back to `defaultMinimumDistance`.
    public let minimumDistance: Double
    /// Accepted points in drawing order, never more than `maximumPoints`. Callers must not keep
    /// a reference across `append(_:)`, or the next append copies the buffer.
    public private(set) var points: [GesturePoint]
    /// Squared minimum distance currently in effect; doubles with each compaction (quadruples squared).
    private var currentMinimumDistanceSquared: Double

    public init(
        maximumPoints: Int = StrokeTrail.defaultMaximumPoints,
        minimumDistance: Double = StrokeTrail.defaultMinimumDistance
    ) {
        self.maximumPoints = max(4, maximumPoints) & ~1
        self.minimumDistance = minimumDistance.isFinite
            ? max(0, minimumDistance)
            : StrokeTrail.defaultMinimumDistance
        self.currentMinimumDistanceSquared = self.minimumDistance * self.minimumDistance
        self.points = []
        self.points.reserveCapacity(self.maximumPoints)
    }

    /// Returns `true` if `point` was stored. Ignores non-finite points. The first point is always
    /// stored. When full, keeps every second point (index 0, 2, 4, …) and doubles the active
    /// minimum distance before storing.
    @discardableResult
    public mutating func append(_ point: GesturePoint) -> Bool {
        guard point.x.isFinite, point.y.isFinite else { return false }
        if let last = points.last {
            let dx = point.x - last.x
            let dy = point.y - last.y
            guard dx * dx + dy * dy >= currentMinimumDistanceSquared else { return false }
        }
        if points.count == maximumPoints {
            compact()
        }
        points.append(point)
        return true
    }

    /// Empties the buffer, keeps capacity and restores `minimumDistance`.
    public mutating func reset() {
        points.removeAll(keepingCapacity: true)
        currentMinimumDistanceSquared = minimumDistance * minimumDistance
    }

    /// Keeps the points at even indices in place and doubles the minimum distance.
    private mutating func compact() {
        var write = 0
        var read = 0
        while read < points.count {
            points[write] = points[read]
            write += 1
            read += 2
        }
        points.removeLast(points.count - write)
        currentMinimumDistanceSquared *= 4
    }
}
