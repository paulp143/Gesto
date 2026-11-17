/// Classifies a vector into one of eight 45° menu sectors.
///
/// Stateless: the caller passes the current selection as `previous`, which gives hysteresis
/// inside the ambiguity band around each sector boundary. O(1), no allocation, no
/// trigonometry; all angle limits are precomputed ratios in `MenuDirectionConfiguration`.
public struct MenuDirectionClassifier: Sendable, Equatable {
    public let configuration: MenuDirectionConfiguration

    public init(configuration: MenuDirectionConfiguration = .default) {
        self.configuration = configuration
    }

    /// Classifies a vector (screen coordinates, `y` down).
    ///
    /// Returns `nil` if a component is non-finite or the vector is shorter than
    /// `configuration.minimumLength`. In that case `previous` is ignored.
    public func classify(dx: Double, dy: Double, previous: MenuDirection?) -> MenuDirection? {
        guard dx.isFinite, dy.isFinite else { return nil }
        guard dx * dx + dy * dy >= configuration.minimumLengthSquared else { return nil }
        return Self.classify(
            dx: dx,
            dy: dy,
            previous: previous,
            cardinalRatio: configuration.cardinalRatio,
            diagonalRatio: configuration.diagonalRatio
        )
    }

    /// Classifies the vector from `origin` to `point`, e.g. menu center to pointer.
    public func classify(from origin: GesturePoint, to point: GesturePoint, previous: MenuDirection?) -> MenuDirection? {
        classify(dx: point.x - origin.x, dy: point.y - origin.y, previous: previous)
    }

    /// Sector decision without length and finiteness checks.
    /// Precondition: both components are finite and not both zero.
    ///
    /// - Core of a main direction: the minor component is at most `major * cardinalRatio`.
    /// - Core of a diagonal: both components are at least `other * diagonalRatio`.
    /// - Otherwise (band around 22.5° or 67.5°): keep `previous` if it is one of the two
    ///   candidates, else use the exact boundary `tan(22.5°)`; a tie goes to the main direction.
    static func classify(
        dx: Double,
        dy: Double,
        previous: MenuDirection?,
        cardinalRatio: Double,
        diagonalRatio: Double
    ) -> MenuDirection {
        let a = abs(dx)
        let b = abs(dy)
        let horizontal: MenuDirection = dx >= 0 ? .right : .left
        let vertical: MenuDirection = dy >= 0 ? .down : .up

        if b <= a * cardinalRatio { return horizontal }
        if a <= b * cardinalRatio { return vertical }

        let diagonal: MenuDirection = switch (horizontal, vertical) {
        case (.right, .up): .upRight
        case (.right, .down): .downRight
        case (.left, .down): .downLeft
        default: .upLeft
        }
        if b >= a * diagonalRatio, a >= b * diagonalRatio { return diagonal }

        let main = b < a ? horizontal : vertical
        if let previous, previous == main || previous == diagonal { return previous }
        if b < a {
            return b <= a * MenuDirectionConfiguration.boundaryRatio ? horizontal : diagonal
        }
        return a <= b * MenuDirectionConfiguration.boundaryRatio ? vertical : diagonal
    }
}
