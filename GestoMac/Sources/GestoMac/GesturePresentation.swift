import GestoCore

/// German VoiceOver texts for gestures. The visible arrow notation is `Gesture.description`.
enum GesturePresentation {
    static func name(for direction: Direction) -> String {
        switch direction {
        case .up: "nach oben"
        case .down: "nach unten"
        case .left: "nach links"
        case .right: "nach rechts"
        }
    }

    /// "hoch", "runter", "links", "rechts" (card titles, issue #95).
    static func word(for direction: Direction) -> String {
        switch direction {
        case .up: "hoch"
        case .down: "runter"
        case .left: "links"
        case .right: "rechts"
        }
    }

    static let emptyGestureName = "Keine Geste"

    /// "Hoch, dann links" for ↑←; "Hoch" for ↑; "Keine Geste" for `Gesture.empty` (issue #95).
    static func readableName(for gesture: Gesture) -> String {
        guard !gesture.isEmpty else { return emptyGestureName }
        let joined = gesture.directions.map(word(for:)).joined(separator: ", dann ")
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }

    /// E.g. "nach oben, nach links" for ↑←; "keine Geste" for `Gesture.empty`.
    static func accessibilityLabel(for gesture: Gesture) -> String {
        guard !gesture.isEmpty else { return "keine Geste" }
        return gesture.directions.map(name(for:)).joined(separator: ", ")
    }
}
