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

    /// E.g. "nach oben, nach links" for ↑←; "keine Geste" for `Gesture.empty`.
    static func accessibilityLabel(for gesture: Gesture) -> String {
        guard !gesture.isEmpty else { return "keine Geste" }
        return gesture.directions.map(name(for:)).joined(separator: ", ")
    }
}
