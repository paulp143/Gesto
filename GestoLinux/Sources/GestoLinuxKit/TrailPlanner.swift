import GestoAgentProtocol
import GestoCore

/// What the X11 agent paints for one new point of the line (issue #350). All lengths are logical pixels relative to
/// the monitor of the stroke; the C layer scales them. The lists are laid out for the C call.
public struct TrailRepaint: Equatable, Sendable {
    /// The pixels to change.
    public let area: DeviceRect
    /// `true`: clear the area and draw the runs anew (arrow and glow); `false`: only draw on top.
    public let replacesArea: Bool
    /// x0, y0, x1, y1 … of all runs, one after the other.
    public let coordinates: [Double]
    /// Number of points of each run.
    public let runLengths: [Int32]
    /// Tip, left and right corner of the arrow as six numbers; `nil` without an arrow.
    public let arrow: [Double]?
    /// Radius of the glow around the line and the arrow; 0 without glow.
    public let glowRadius: Double
}

/// Keeps the points of the running stroke and says what to paint for each new one (issues #177, #350). Pure, so it
/// is tested without X11.
public struct TrailPlanner: Sendable {
    private let lineWidth: Double
    private let effects: TrailEffectsMessage
    private var trail = StrokeTrail()

    public init(lineWidth: Double, effects: TrailEffectsMessage) {
        self.lineWidth = lineWidth
        self.effects = effects
    }

    public mutating func begin(x: Double, y: Double) {
        trail.reset()
        trail.append(GesturePoint(x: x, y: y, timestamp: 0))
    }

    /// `nil` if nothing visible changes: before `begin`, for a point closer than the minimum distance.
    public mutating func add(x: Double, y: Double) -> TrailRepaint? {
        guard let previous = trail.points.last,
              trail.append(GesturePoint(x: x, y: y, timestamp: 0)) else { return nil }
        let points = [previous.x, previous.y, x, y]
        return TrailRepaint(
            area: area(around: points), replacesArea: false, coordinates: points, runLengths: [2],
            arrow: nil, glowRadius: 0
        )
    }

    /// The whole pixels around the points, with half the line width and two pixels for the edge.
    private func area(around points: [Double]) -> DeviceRect {
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity
        for index in stride(from: 0, to: points.count, by: 2) {
            minX = min(minX, points[index])
            maxX = max(maxX, points[index])
            minY = min(minY, points[index + 1])
            maxY = max(maxY, points[index + 1])
        }
        let margin = lineWidth / 2 + 2
        let x = Int((minX - margin).rounded(.down)), y = Int((minY - margin).rounded(.down))
        return DeviceRect(
            x: x, y: y,
            width: Int((maxX + margin).rounded(.up)) - x, height: Int((maxY + margin).rounded(.up)) - y
        )
    }
}
