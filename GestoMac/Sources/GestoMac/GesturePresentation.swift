import GestoCore

/// German VoiceOver texts for gestures. The visible arrow notation is `Gesture.description`.
enum GesturePresentation {
    static func name(for direction: Direction) -> String {
        switch direction {
        case .up: Localization.text(de: "nach oben", en: "up")
        case .down: Localization.text(de: "nach unten", en: "down")
        case .left: Localization.text(de: "nach links", en: "left")
        case .right: Localization.text(de: "nach rechts", en: "right")
        }
    }

    /// "hoch", "runter", "links", "rechts" (card titles, issue #95).
    static func word(for direction: Direction) -> String {
        switch direction {
        case .up: Localization.text(de: "hoch", en: "up")
        case .down: Localization.text(de: "runter", en: "down")
        case .left: Localization.text(de: "links", en: "left")
        case .right: Localization.text(de: "rechts", en: "right")
        }
    }

    static var emptyGestureName: String { Localization.text(de: "Keine Geste", en: "No gesture") }

    /// "Hoch, dann links" for ↑←; "Hoch" for ↑; "Keine Geste" for `Gesture.empty` (issue #95).
    static func readableName(for gesture: Gesture) -> String {
        guard !gesture.isEmpty else { return emptyGestureName }
        let joined = gesture.directions.map(word(for:)).joined(separator: Localization.text(de: ", dann ", en: ", then "))
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }

    /// E.g. "nach oben, nach links" for ↑←; "keine Geste" for `Gesture.empty`.
    static func accessibilityLabel(for gesture: Gesture) -> String {
        guard !gesture.isEmpty else { return Localization.text(de: "keine Geste", en: "no gesture") }
        return gesture.directions.map(name(for:)).joined(separator: ", ")
    }
}
