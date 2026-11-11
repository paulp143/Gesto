/// One of the four main directions of a gesture segment.
///
/// Coordinates follow the screen convention used by CGEvent and Win32: the origin is top-left
/// and `y` grows downward. `up` therefore means a decreasing `y`.
public enum Direction: String, Sendable, Codable, CaseIterable {
    case up
    case down
    case left
    case right

    /// Arrow symbol for logs and debugging output.
    public var symbol: Character {
        switch self {
        case .up: "↑"
        case .down: "↓"
        case .left: "←"
        case .right: "→"
        }
    }
}
