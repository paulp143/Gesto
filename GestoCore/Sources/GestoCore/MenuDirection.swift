/// One of the eight menu directions (45° sectors).
///
/// Coordinates follow the screen convention used by `Direction`: the origin is top-left and
/// `y` grows downward. Case order equals slot order: clockwise starting at `up`.
public enum MenuDirection: String, Sendable, CaseIterable {
    case up
    case upRight
    case right
    case downRight
    case down
    case downLeft
    case left
    case upLeft

    /// Slot position 0...7, clockwise from `up`. Equals the index in `allCases`.
    public var slotIndex: Int {
        switch self {
        case .up: 0
        case .upRight: 1
        case .right: 2
        case .downRight: 3
        case .down: 4
        case .downLeft: 5
        case .left: 6
        case .upLeft: 7
        }
    }

    /// Arrow symbol for logs and debugging output.
    public var symbol: Character {
        switch self {
        case .up: "↑"
        case .upRight: "↗"
        case .right: "→"
        case .downRight: "↘"
        case .down: "↓"
        case .downLeft: "↙"
        case .left: "←"
        case .upLeft: "↖"
        }
    }

    /// `true` for the four in-between directions.
    public var isDiagonal: Bool {
        switch self {
        case .up, .right, .down, .left: false
        case .upRight, .downRight, .downLeft, .upLeft: true
        }
    }

    /// The main direction with the same name.
    public init(_ direction: Direction) {
        switch direction {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        }
    }
}
