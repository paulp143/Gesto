/// Ring geometry of the app menu, shared by hit-testing (core) and drawing (GestoMac), so what the
/// user sees is exactly what a click hits.
///
/// Screen coordinates, `y` grows downward. The eight icons sit on a circle around the ring
/// centre, one per `MenuDirection`. A point hits the sector of its direction if it lies between
/// `innerRadius` and `outerRadius`. O(1) per query, no square root, no trigonometry.
public struct AppMenuRing: Sendable, Equatable {
    /// Icon edge 44 pt, centres 80 pt from the ring centre. With these values a whole icon square
    /// lies inside its 45° sector, so any click on an icon selects that icon.
    public static let standard = AppMenuRing(iconSize: 44, iconRadius: 80, innerRadius: 28, outerRadius: 112)

    /// Factor by which the icon under the pointer grows.
    public static let highlightScale = 1.3

    /// Icon edge length.
    public let iconSize: Double
    /// Distance from the ring centre to an icon centre.
    public let iconRadius: Double
    /// Dead zone: a click closer to the centre than this hits no icon.
    public let innerRadius: Double
    /// A click farther from the centre than this hits no icon.
    public let outerRadius: Double

    private let classifier: MenuDirectionClassifier
    private let outerRadiusSquared: Double

    public init(iconSize: Double, iconRadius: Double, innerRadius: Double, outerRadius: Double) {
        self.iconSize = iconSize
        self.iconRadius = iconRadius
        self.innerRadius = innerRadius
        self.outerRadius = outerRadius
        self.classifier = MenuDirectionClassifier(
            configuration: MenuDirectionConfiguration(minimumLength: innerRadius, boundaryTolerance: 0)
        )
        self.outerRadiusSquared = outerRadius * outerRadius
    }

    /// Side of the square that holds the ring.
    public var diameter: Double { 2 * outerRadius }

    /// Offset of the icon centre from the ring centre (`y` down). Diagonals use √½ of the radius.
    public func iconCenterOffset(for direction: MenuDirection) -> (dx: Double, dy: Double) {
        let straight = iconRadius
        let diagonal = iconRadius * 0.5.squareRoot()
        switch direction {
        case .up: return (0, -straight)
        case .upRight: return (diagonal, -diagonal)
        case .right: return (straight, 0)
        case .downRight: return (diagonal, diagonal)
        case .down: return (0, straight)
        case .downLeft: return (-diagonal, diagonal)
        case .left: return (-straight, 0)
        case .upLeft: return (-diagonal, -diagonal)
        }
    }

    /// The sector under `point`, or `nil` inside `innerRadius`, beyond `outerRadius`, or if a
    /// coordinate is not finite. Exact sector boundaries (no hysteresis): the tie goes to the
    /// main direction.
    public func direction(at point: GesturePoint, center: GesturePoint) -> MenuDirection? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        guard dx.isFinite, dy.isFinite, dx * dx + dy * dy <= outerRadiusSquared else { return nil }
        return classifier.classify(dx: dx, dy: dy, previous: nil)
    }
}
