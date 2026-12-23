/// Arrow head lying on the live tip of the stroke trail. Pure geometry in `GesturePoint` space (origin
/// top-left, y down). The line is never changed: it runs through every trail point and ends inside the arrow.
public struct TrailArrow: Equatable, Sendable {
    /// Unit vector the arrow points along.
    public struct Heading: Equatable, Sendable {
        public let dx: Double
        public let dy: Double

        public init(dx: Double, dy: Double) {
            self.dx = dx
            self.dy = dy
        }
    }

    /// Path length back from the tip over which the heading is measured. Along the line, not straight, so the
    /// arrow keeps turning in circles narrower than this.
    public static let headingArc: Double = 12
    /// Straight distance over `headingArc` needed for the first arrow of a stroke, so jitter shows none.
    public static let minimumFirstChord: Double = 9
    /// Straight distance needed to turn an arrow that already shows; below it the old heading stays.
    public static let minimumChord: Double = 5
    /// Trail points searched backwards for `headingArc`. Bounds the work per pointer event.
    public static let maximumLookback = 64
    /// Half the base width as a share of the arrow length.
    public static let halfWidthRatio: Double = 0.65

    /// Arrow length: `max(12, 3.5 · lineWidth) · scale`.
    public static func length(lineWidth: Double, scale: Double) -> Double {
        max(12, 3.5 * lineWidth) * scale
    }

    public let heading: Heading
    /// One line width ahead of the last trail point, so the round end of the line stays inside the arrow.
    public let tip: GesturePoint
    public let baseLeft: GesturePoint
    public let baseRight: GesturePoint

    /// `previousHeading` is the heading of the arrow before, in the same stroke; `nil` at the start of one.
    ///
    /// `nil` for fewer than 2 points, a non-finite or non-positive width or scale, or without a new and a
    /// previous heading.
    public init?(points: [GesturePoint], lineWidth: Double, scale: Double, previousHeading: Heading?) {
        guard points.count >= 2,
              lineWidth.isFinite, lineWidth > 0,
              scale.isFinite, scale > 0,
              let heading = Self.heading(
                  of: points, minimumChord: previousHeading == nil ? Self.minimumFirstChord : Self.minimumChord
              ) ?? previousHeading else { return nil }
        let last = points[points.count - 1]
        let length = Self.length(lineWidth: lineWidth, scale: scale)
        let tip = GesturePoint(
            x: last.x + heading.dx * lineWidth, y: last.y + heading.dy * lineWidth, timestamp: last.timestamp
        )
        let triangle = ArrowTriangle(
            tipX: tip.x, tipY: tip.y, ux: heading.dx, uy: heading.dy,
            length: length, halfWidth: length * Self.halfWidthRatio
        )
        self.heading = heading
        self.tip = tip
        self.baseLeft = GesturePoint(x: triangle.leftX, y: triangle.leftY, timestamp: last.timestamp)
        self.baseRight = GesturePoint(x: triangle.rightX, y: triangle.rightY, timestamp: last.timestamp)
    }

    /// Direction from the point `headingArc` back along the line, interpolated, to the last point.
    private static func heading(of points: [GesturePoint], minimumChord: Double) -> Heading? {
        let last = points.count - 1
        let tip = points[last]
        var travelled = 0.0
        var index = last
        while index > 0, last - index < maximumLookback {
            let near = points[index]
            let far = points[index - 1]
            let dx = far.x - near.x
            let dy = far.y - near.y
            let segment = (dx * dx + dy * dy).squareRoot()
            if travelled + segment >= headingArc {
                let fraction = segment > 0 ? (headingArc - travelled) / segment : 0
                let chordX = tip.x - (near.x + dx * fraction)
                let chordY = tip.y - (near.y + dy * fraction)
                let chord = (chordX * chordX + chordY * chordY).squareRoot()
                guard chord >= minimumChord else { return nil }
                return Heading(dx: chordX / chord, dy: chordY / chord)
            }
            travelled += segment
            index -= 1
        }
        return nil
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
