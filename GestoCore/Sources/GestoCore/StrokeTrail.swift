/// Bounded, thinned point buffer for drawing a stroke trail. No allocation after `init`.
///
/// Points closer than the minimum distance are dropped. When the buffer is full, the flattest points go
/// first, so turns and reversals of a long stroke survive with bounded memory and amortized O(1) appends.
public struct StrokeTrail: Sendable {
    public static let defaultMaximumPoints = 2048
    public static let defaultMinimumDistance: Double = 3
    /// Newest points that thinning never removes, fewer in a small buffer.
    private static let protectedNewestPoints = 8
    /// How far a point may lie off the line between its neighbours to be removed, at first.
    private static let initialTolerance: Double = 0.25

    /// Clamped to at least 4 and rounded down to an even number.
    public let maximumPoints: Int
    /// Clamped to at least 0; a non-finite value falls back to `defaultMinimumDistance`.
    public let minimumDistance: Double
    /// Accepted points in drawing order, never more than `maximumPoints`. Callers must not keep
    /// a reference across `append(_:)`, or the next append copies the buffer.
    public private(set) var points: [GesturePoint]
    /// Squared tolerance of the thinning; doubles whenever too few points are flat enough.
    private var toleranceSquared = StrokeTrail.initialTolerance * StrokeTrail.initialTolerance

    public init(
        maximumPoints: Int = StrokeTrail.defaultMaximumPoints,
        minimumDistance: Double = StrokeTrail.defaultMinimumDistance
    ) {
        self.maximumPoints = max(4, maximumPoints) & ~1
        self.minimumDistance = minimumDistance.isFinite
            ? max(0, minimumDistance)
            : StrokeTrail.defaultMinimumDistance
        self.points = []
        self.points.reserveCapacity(self.maximumPoints)
    }

    /// Returns `true` if `point` was stored. Ignores non-finite points. The first point is always
    /// stored. A full buffer is thinned out before storing.
    @discardableResult
    public mutating func append(_ point: GesturePoint) -> Bool {
        guard point.x.isFinite, point.y.isFinite else { return false }
        if let last = points.last {
            let dx = point.x - last.x
            let dy = point.y - last.y
            guard dx * dx + dy * dy >= minimumDistance * minimumDistance else { return false }
        }
        if points.count == maximumPoints {
            thinOut()
        }
        points.append(point)
        return true
    }

    /// Empties the buffer, keeps capacity and restores the thinning tolerance.
    public mutating func reset() {
        points.removeAll(keepingCapacity: true)
        toleranceSquared = Self.initialTolerance * Self.initialTolerance
    }

    /// Removes at least a quarter of the points, in place: one pass from the start, never two neighbours.
    /// The first and the newest points stay.
    private mutating func thinOut() {
        let count = points.count
        let end = count - max(1, min(Self.protectedNewestPoints, count / 4))
        // The tolerance ends at infinity at the latest, where every other point may go.
        while removableCount(before: end) < count / 4 {
            toleranceSquared *= 2
        }
        var write = 1
        var removedPrevious = false
        for read in 1..<count {
            if read < end, !removedPrevious, isFlat(read) {
                removedPrevious = true
                continue
            }
            removedPrevious = false
            points[write] = points[read]
            write += 1
        }
        points.removeLast(count - write)
    }

    private func removableCount(before end: Int) -> Int {
        var removable = 0
        var removedPrevious = false
        for index in 1..<end {
            removedPrevious = !removedPrevious && isFlat(index)
            if removedPrevious { removable += 1 }
        }
        return removable
    }

    /// Whether the point lies within the tolerance of the segment between its neighbours. The tip of a
    /// reversal is far from that segment, although it is on the same line.
    private func isFlat(_ index: Int) -> Bool {
        let previous = points[index - 1], point = points[index], next = points[index + 1]
        let dx = next.x - previous.x
        let dy = next.y - previous.y
        let lengthSquared = dx * dx + dy * dy
        var along = lengthSquared > 0
            ? ((point.x - previous.x) * dx + (point.y - previous.y) * dy) / lengthSquared
            : 0
        along = min(1, max(0, along))
        let offX = point.x - previous.x - along * dx
        let offY = point.y - previous.y - along * dy
        // Negated, so an overflow to NaN counts as flat and the loop above ends.
        return !(offX * offX + offY * offY > toleranceSquared)
    }
}
