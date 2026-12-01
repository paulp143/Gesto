import Foundation // `folding(options:locale:)`. Available on all platforms via swift-corelibs-foundation.

/// Search text of the gesture list in the settings (issue #177), parsed once per change. Both platforms use
/// it, so the filter behaves the same everywhere. It runs on a settings text field change, never per
/// pointer event.
///
/// A query is read in two ways at once, and a row matches if either fits:
/// - as directions, when every word is a direction ("↓→", "runter, rechts", "runter dann rechts"): they must
///   occur as a contiguous run in the gesture;
/// - as text, which must be contained in the action title, ignoring case and accents.
public struct GestureSearchQuery: Equatable, Sendable {
    private let text: String
    /// `nil` unless the whole query consists of direction words and arrows.
    private let directions: [Direction]?

    public init(_ query: String) {
        let normalized = Self.normalize(query)
        text = normalized
        directions = Self.parseDirections(normalized)
    }

    /// `true` for an empty or blank query, which matches every row.
    public var isEmpty: Bool { text.isEmpty }

    /// `true` for an empty query. Otherwise `true` if the query's directions occur as a contiguous run in
    /// `gesture`, or if the normalized `actionTitle` contains the normalized query.
    public func matches(gesture: Gesture, actionTitle: String) -> Bool {
        if isEmpty { return true }
        if let directions, Self.contains(directions, in: gesture.directions) { return true }
        return Self.normalize(actionTitle).contains(text)
    }

    /// Trimmed, lowercased and without diacritics, so "Zurück" and "zuruck" are equal.
    private static func normalize(_ string: String) -> String {
        string.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
    }

    private static let words: [String: Direction] = [
        "hoch": .up, "oben": .up, "rauf": .up, "auf": .up, "up": .up,
        "runter": .down, "unten": .down, "ab": .down, "down": .down,
        "links": .left, "left": .left,
        "rechts": .right, "right": .right,
    ]

    private static let arrows: [Character: Direction] = [
        "↑": .up, "↓": .down, "←": .left, "→": .right,
    ]

    /// Directions of `normalized` if every token is a direction word or an arrow, else `nil`. Tokens are
    /// separated by white space, "," and "-"; an arrow is a token of its own even without a separator;
    /// the connecting word "dann" is dropped.
    private static func parseDirections(_ normalized: String) -> [Direction]? {
        var tokens: [String] = []
        var word = ""
        func flush() {
            if !word.isEmpty { tokens.append(word) }
            word = ""
        }
        for character in normalized {
            if character.isWhitespace || character == "," || character == "-" {
                flush()
            } else if arrows[character] != nil {
                flush()
                tokens.append(String(character))
            } else {
                word.append(character)
            }
        }
        flush()

        var result: [Direction] = []
        for token in tokens where token != "dann" {
            if token.count == 1, let first = token.first, let direction = arrows[first] {
                result.append(direction)
            } else if let direction = words[token] {
                result.append(direction)
            } else {
                return nil
            }
        }
        return result.isEmpty ? nil : result
    }

    private static func contains(_ needle: [Direction], in haystack: [Direction]) -> Bool {
        guard !needle.isEmpty, needle.count <= haystack.count else { return false }
        for start in 0...(haystack.count - needle.count)
        where haystack[start..<(start + needle.count)].elementsEqual(needle) {
            return true
        }
        return false
    }
}
