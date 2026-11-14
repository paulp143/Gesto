/// One gesture with the action it triggers, for hint and help lists (issue #27).
public struct GestureBinding: Sendable, Equatable {
    public let gesture: Gesture
    public let action: BoundAction

    public init(gesture: Gesture, action: BoundAction) {
        self.gesture = gesture
        self.action = action
    }
}

extension ActionResolver {
    /// Enabled bindings whose gesture strictly extends `prefix`: more directions and the same
    /// leading directions. `prefix` itself and bindings of disabled built-in actions are left
    /// out. Ordered by direction count, then lexicographically with ↑ < ↓ < ← < →; at most
    /// `limit` entries. `prefix == .empty` lists every enabled binding. `limit <= 0` returns `[]`.
    ///
    /// Linear in the number of bindings plus a sort of the matches. The platform layer calls it
    /// at most once per added direction, never per pointer event.
    public func continuations(of prefix: Gesture, limit: Int) -> [GestureBinding] {
        guard limit > 0 else { return [] }
        let prefixDirections = prefix.directions
        var matches: [GestureBinding] = []
        for (gesture, action) in bindings.actions {
            guard gesture.directions.count > prefixDirections.count,
                  gesture.directions.starts(with: prefixDirections) else { continue }
            if case .builtIn(let builtIn) = action, disabledActions.contains(builtIn) { continue }
            matches.append(GestureBinding(gesture: gesture, action: action))
        }
        matches.sort { Gesture.precedesInHints($0.gesture, $1.gesture) }
        return Array(matches.prefix(limit))
    }
}

extension Gesture {
    /// Fixed order of hint lists: fewer directions first, then lexicographically by
    /// `Direction.hintRank`. Total for distinct gestures, so dictionary order never leaks.
    public static func precedesInHints(_ lhs: Gesture, _ rhs: Gesture) -> Bool {
        if lhs.directions.count != rhs.directions.count {
            return lhs.directions.count < rhs.directions.count
        }
        return lhs.directions.lexicographicallyPrecedes(rhs.directions) { $0.hintRank < $1.hintRank }
    }
}

extension Direction {
    /// Position in hint lists: up 0, down 1, left 2, right 3.
    var hintRank: Int {
        switch self {
        case .up: 0
        case .down: 1
        case .left: 2
        case .right: 3
        }
    }
}
