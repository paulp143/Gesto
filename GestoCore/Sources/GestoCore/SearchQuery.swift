import Foundation

/// Selected text normalized for a search: control characters, tabs and newlines become spaces,
/// runs of whitespace collapse to one space, trimmed, at most `maximumLength` characters.
///
/// The normalization stops reading the selection as soon as the result is full, so a selection
/// of any length costs at most the work for its first `maximumLength` normalized characters.
public struct SearchQuery: Sendable, Hashable {
    /// Longest query in characters. Longer selections are cut, never rejected.
    public static let maximumLength = 200

    /// The normalized text. Never empty, never starts or ends with a space.
    public let text: String

    /// Returns `nil` for empty, whitespace-only or control-character-only input.
    public init?(selection: String) {
        var normalized = ""
        var lastWasSeparator = true // Drops leading separators.
        for character in selection {
            if Self.isSeparator(character) {
                if !lastWasSeparator {
                    normalized.append(" ")
                    lastWasSeparator = true
                }
            } else {
                normalized.append(character)
                lastWasSeparator = false
            }
            if normalized.count >= Self.maximumLength { break }
        }
        let capped = String(normalized.prefix(Self.maximumLength))
        let trimmed = capped.hasSuffix(" ") ? String(capped.dropLast()) : capped
        guard !trimmed.isEmpty else { return nil }
        text = trimmed
    }

    /// A character counts as a separator when every one of its scalars is whitespace or a control character.
    private static func isSeparator(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { scalar in
            CharacterSet.whitespacesAndNewlines.contains(scalar) || CharacterSet.controlCharacters.contains(scalar)
        }
    }
}
