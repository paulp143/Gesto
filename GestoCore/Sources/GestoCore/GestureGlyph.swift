/// Line and arrow head of a small gesture icon for the HUD (issue #305), like the website icons.
/// Coordinates lie in a `side × side` box, origin top-left, y down. Only gestures with one or two
/// directions have a glyph; longer gestures keep the arrow text.
public struct GestureGlyph: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public let x: Double
        public let y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public static let maximumDirections = 2
    /// Sideways step before a reversal (↑↓, ←→ …), in units of one direction's length.
    public static let uTurnOffset = 0.3

    /// Polyline from the start to just before the head (base minus half the line width).
    public let line: [Point]
    public let tip: Point
    public let baseLeft: Point
    public let baseRight: Point

    /// `nil` for an empty gesture, more than `maximumDirections`, or a box too small for the head.
    public init?(_ gesture: Gesture, side: Double, padding: Double, lineWidth: Double, headLength: Double) {
        let directions = gesture.directions
        guard !directions.isEmpty, directions.count <= Self.maximumDirections else { return nil }
        let halfWidth = headLength * TrailArrowHead.halfWidthRatio
        let inset = padding + halfWidth
        let available = side - 2 * inset
        guard available > headLength else { return nil }

        // Unit path: one unit per direction, a sideways jog before a reversal.
        var raw: [(x: Double, y: Double)] = [(0, 0)]
        var x = 0.0
        var y = 0.0
        var previous: Direction?
        for direction in directions {
            if let previous, Self.isReversal(previous, direction) {
                if previous == .up || previous == .down {
                    x += Self.uTurnOffset
                } else {
                    y += Self.uTurnOffset
                }
                raw.append((x, y))
            }
            switch direction {
            case .up: y -= 1
            case .down: y += 1
            case .left: x -= 1
            case .right: x += 1
            }
            raw.append((x, y))
            previous = direction
        }

        let minX = raw.map(\.x).min() ?? 0
        let maxX = raw.map(\.x).max() ?? 0
        let minY = raw.map(\.y).min() ?? 0
        let maxY = raw.map(\.y).max() ?? 0
        let scale = available / max(maxX - minX, maxY - minY)
        let offsetX = (side - (maxX - minX) * scale) / 2 - minX * scale
        let offsetY = (side - (maxY - minY) * scale) / 2 - minY * scale
        let points = raw.map { Point(x: $0.x * scale + offsetX, y: $0.y * scale + offsetY) }

        let tip = points[points.count - 1]
        let from = points[points.count - 2]
        let dx = tip.x - from.x
        let dy = tip.y - from.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let ux = dx / distance
        let uy = dy / distance
        let triangle = ArrowTriangle(
            tipX: tip.x, tipY: tip.y, ux: ux, uy: uy, length: headLength, halfWidth: halfWidth
        )
        var line = Array(points.dropLast())
        line.append(Point(x: triangle.baseX - ux * lineWidth / 2, y: triangle.baseY - uy * lineWidth / 2))
        self.line = line
        self.tip = tip
        self.baseLeft = Point(x: triangle.leftX, y: triangle.leftY)
        self.baseRight = Point(x: triangle.rightX, y: triangle.rightY)
    }

    private static func isReversal(_ first: Direction, _ second: Direction) -> Bool {
        switch (first, second) {
        case (.up, .down), (.down, .up), (.left, .right), (.right, .left): true
        default: false
        }
    }
}
