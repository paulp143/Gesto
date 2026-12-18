/// Arrow head at the live tip of the stroke trail (issue #303). Pure geometry in `GesturePoint` space
/// (origin top-left, y down). The direction comes from a chord of at least `minimumChordLength` back
/// from the tip, so hand jitter of a few points does not turn the arrow.
public struct TrailArrowHead: Equatable, Sendable {
    /// Shortest chord that gives a direction; a shorter trail shows no arrow.
    public static let minimumChordLength: Double = 16
    /// Upper bound for the trail points searched backwards for the chord start. Bounds the work per pointer event.
    public static let maximumLookback = 64

    /// Trail points searched backwards for a chord of `chord` points: 1.5 times the points a straight move at
    /// `StrokeTrail.defaultMinimumDistance` spacing needs, so a curve or a slow move still finds its anchor,
    /// at most `maximumLookback`. A large arrow (width 12 at 200 %) needs a 90 pt chord; a fixed 32 points
    /// at 3 pt spacing would not reach it on a curve and the arrow would flicker off.
    public static func lookback(forChord chord: Double) -> Int {
        let steps = (1.5 * chord / StrokeTrail.defaultMinimumDistance).rounded(.up)
        guard steps.isFinite else { return maximumLookback }
        return min(maximumLookback, max(1, Int(min(steps, Double(maximumLookback)))))
    }
    /// Half the base width as a share of the arrow length.
    public static let halfWidthRatio: Double = 0.65

    /// Arrow length: `max(12, 3.5 · lineWidth) · scale`.
    public static func length(lineWidth: Double, scale: Double) -> Double {
        max(12, 3.5 * lineWidth) * scale
    }

    /// Last trail index the line keeps; the line then continues straight to `lineEnd`.
    public let lineEndIndex: Int
    /// End of the line: the arrow base minus half the line width, so the round cap stops at the base.
    public let lineEnd: GesturePoint
    /// The arrow point, equal to the last trail point.
    public let tip: GesturePoint
    public let baseLeft: GesturePoint
    public let baseRight: GesturePoint

    /// `nil` for fewer than 2 points, a non-finite or non-positive width or scale, or when no point
    /// within `lookback(forChord:)` lies at least the chord length away from the tip.
    public init?(points: [GesturePoint], lineWidth: Double, scale: Double) {
        guard points.count >= 2,
              lineWidth.isFinite, lineWidth > 0,
              scale.isFinite, scale > 0 else { return nil }
        let length = Self.length(lineWidth: lineWidth, scale: scale)
        let chord = max(Self.minimumChordLength, length + lineWidth / 2)
        let chordSquared = chord * chord
        let last = points.count - 1
        let tip = points[last]
        let lowest = max(0, last - Self.lookback(forChord: chord))
        var anchorIndex: Int?
        var index = last - 1
        while index >= lowest {
            let dx = tip.x - points[index].x
            let dy = tip.y - points[index].y
            if dx * dx + dy * dy >= chordSquared {
                anchorIndex = index
                break
            }
            index -= 1
        }
        guard let anchorIndex else { return nil }
        let anchor = points[anchorIndex]
        let dx = tip.x - anchor.x
        let dy = tip.y - anchor.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let ux = dx / distance
        let uy = dy / distance
        let triangle = ArrowTriangle(
            tipX: tip.x, tipY: tip.y, ux: ux, uy: uy,
            length: length, halfWidth: length * Self.halfWidthRatio
        )
        self.lineEndIndex = anchorIndex
        self.tip = tip
        self.baseLeft = GesturePoint(x: triangle.leftX, y: triangle.leftY, timestamp: tip.timestamp)
        self.baseRight = GesturePoint(x: triangle.rightX, y: triangle.rightY, timestamp: tip.timestamp)
        self.lineEnd = GesturePoint(
            x: triangle.baseX - ux * lineWidth / 2,
            y: triangle.baseY - uy * lineWidth / 2,
            timestamp: tip.timestamp
        )
    }
}

/// Corners of an arrow head with its point at (tipX, tipY), pointing along the unit vector (ux, uy).
/// Shared by the trail arrow and the HUD symbol (`GestureGlyph`).
struct ArrowTriangle: Equatable, Sendable {
    let baseX: Double
    let baseY: Double
    let leftX: Double
    let leftY: Double
    let rightX: Double
    let rightY: Double

    init(tipX: Double, tipY: Double, ux: Double, uy: Double, length: Double, halfWidth: Double) {
        baseX = tipX - ux * length
        baseY = tipY - uy * length
        // Normal (-uy, ux).
        leftX = baseX - uy * halfWidth
        leftY = baseY + ux * halfWidth
        rightX = baseX + uy * halfWidth
        rightY = baseY - ux * halfWidth
    }
}
