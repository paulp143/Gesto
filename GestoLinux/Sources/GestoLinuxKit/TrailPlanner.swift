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
///
/// Without arrow and glow each new point is one segment on top. With them the line ends at the base of the arrow,
/// which moves with the pointer, so the area of the old and the new end is cleared and painted anew, including every
/// part of the line that crosses it.
public struct TrailPlanner: Sendable {
    /// A box in logical pixels.
    private struct Box: Sendable {
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity

        mutating func add(_ x: Double, _ y: Double) {
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, x)
            maxY = max(maxY, y)
        }

        mutating func add(_ other: Box) {
            guard other.minX <= other.maxX else { return }
            add(other.minX, other.minY)
            add(other.maxX, other.maxY)
        }

        func rect(margin: Double) -> DeviceRect {
            let x = Int((minX - margin).rounded(.down)), y = Int((minY - margin).rounded(.down))
            return DeviceRect(
                x: x, y: y,
                width: Int((maxX + margin).rounded(.up)) - x, height: Int((maxY + margin).rounded(.up)) - y
            )
        }
    }

    private let lineWidth: Double
    private let effects: TrailEffectsMessage
    private var trail = StrokeTrail()
    /// The end of the last picture: the index the line ends at and the box of the parts that move.
    private var lineEndIndex = 0
    private var headBox = Box()
    /// Everything painted so far, for the case that the points were thinned out.
    private var painted = Box()

    public init(lineWidth: Double, effects: TrailEffectsMessage) {
        self.lineWidth = lineWidth
        self.effects = effects
    }

    private var drawsAnew: Bool { effects.showsArrow || effects.showsGlow }

    private var glowRadius: Double { effects.showsGlow ? max(6, 1.5 * lineWidth) : 0 }

    private var margin: Double { lineWidth / 2 + glowRadius + 2 }

    public mutating func begin(x: Double, y: Double) {
        trail.reset()
        trail.append(GesturePoint(x: x, y: y, timestamp: 0))
        lineEndIndex = 0
        headBox = Box()
        painted = Box()
    }

    /// `nil` if nothing visible changes: before `begin`, for a point closer than the minimum distance.
    public mutating func add(x: Double, y: Double) -> TrailRepaint? {
        let count = trail.points.count
        guard let previous = trail.points.last,
              trail.append(GesturePoint(x: x, y: y, timestamp: 0)) else { return nil }
        guard drawsAnew else {
            let coordinates = [previous.x, previous.y, x, y]
            var box = Box()
            box.add(previous.x, previous.y)
            box.add(x, y)
            return TrailRepaint(
                area: box.rect(margin: margin), replacesArea: false, coordinates: coordinates, runLengths: [2],
                arrow: nil, glowRadius: 0
            )
        }

        let points = trail.points
        let head = arrowHead()
        let end = head?.lineEndIndex ?? points.count - 1
        var newHead = Box()
        for point in points[min(end, points.count - 1)...] { newHead.add(point.x, point.y) }
        if let head { for corner in [head.lineEnd, head.tip, head.baseLeft, head.baseRight] { newHead.add(corner.x, corner.y) } }

        var box = newHead
        if points.count <= count {
            // The points were thinned out: anything may have moved.
            box.add(painted)
        } else {
            box.add(headBox)
            for point in points[min(lineEndIndex, end, points.count - 2)...] { box.add(point.x, point.y) }
        }
        lineEndIndex = end
        headBox = newHead
        painted.add(box)
        return repaint(box.rect(margin: margin), head: head)
    }

    /// The whole current picture, as one repaint.
    func whole() -> TrailRepaint {
        var box = Box()
        for point in trail.points { box.add(point.x, point.y) }
        box.add(painted)
        return repaint(box.rect(margin: margin), head: arrowHead())
    }

    private func arrowHead() -> TrailArrowHead? {
        guard effects.showsArrow else { return nil }
        return TrailArrowHead(points: trail.points, lineWidth: lineWidth, scale: Double(effects.arrowPercent) / 100)
    }

    /// The runs of the line that cross `area`, and the arrow.
    private func repaint(_ area: DeviceRect, head: TrailArrowHead?) -> TrailRepaint {
        var line = trail.points
        if let head { line = Array(trail.points[0...head.lineEndIndex]) + [head.lineEnd] }
        var coordinates: [Double] = []
        var runLengths: [Int32] = []
        var isRunning = false
        for index in line.indices.dropLast() {
            let a = line[index], b = line[index + 1]
            guard crosses(a, b, area) else {
                isRunning = false
                continue
            }
            if isRunning {
                coordinates += [b.x, b.y]
                runLengths[runLengths.count - 1] += 1
            } else {
                coordinates += [a.x, a.y, b.x, b.y]
                runLengths.append(2)
                isRunning = true
            }
        }
        let arrow = head.map { [$0.tip.x, $0.tip.y, $0.baseLeft.x, $0.baseLeft.y, $0.baseRight.x, $0.baseRight.y] }
        return TrailRepaint(
            area: area, replacesArea: true, coordinates: coordinates, runLengths: runLengths, arrow: arrow,
            glowRadius: glowRadius
        )
    }

    /// `true` if the box of the segment, widened by the line and the glow, meets `area`.
    private func crosses(_ a: GesturePoint, _ b: GesturePoint, _ area: DeviceRect) -> Bool {
        let pad = margin
        return max(a.x, b.x) + pad >= Double(area.x) && min(a.x, b.x) - pad <= Double(area.x + area.width)
            && max(a.y, b.y) + pad >= Double(area.y) && min(a.y, b.y) - pad <= Double(area.y + area.height)
    }
}
