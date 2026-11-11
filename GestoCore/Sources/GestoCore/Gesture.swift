/// A recognized gesture: an ordered sequence of directions without consecutive duplicates.
public struct Gesture: Hashable, Sendable, CustomStringConvertible {
    /// Directions in drawing order. Never contains two equal neighbors.
    public let directions: [Direction]

    /// The gesture without any direction (e.g. a click or a jitter below the minimum length).
    public static let empty = Gesture(uncheckedMerged: [])

    /// Creates a gesture and merges consecutive equal directions (→→↓ becomes →↓).
    public init(_ directions: [Direction]) {
        var merged: [Direction] = []
        merged.reserveCapacity(directions.count)
        for direction in directions where merged.last != direction {
            merged.append(direction)
        }
        self.directions = merged
    }

    /// Variadic convenience: `Gesture(.up, .left)`.
    public init(_ directions: Direction...) {
        self.init(directions)
    }

    /// Internal fast path for callers that already guarantee merged input.
    init(uncheckedMerged directions: [Direction]) {
        self.directions = directions
    }

    public var isEmpty: Bool { directions.isEmpty }

    /// Arrow notation, e.g. "↑←". Empty string for `Gesture.empty`.
    public var description: String { String(directions.map(\.symbol)) }
}
