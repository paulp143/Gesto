import Foundation

/// A shortcut the user defined in the settings (issue #75 creates them; #72 binds them).
public struct UserShortcut: Hashable, Sendable, Identifiable {
    /// Non-empty, stable; #75 generates `UUID().uuidString`.
    public let id: String
    /// Trimmed, non-empty. Shown in the HUD and the settings.
    public let title: String
    public let keys: KeyCombination

    /// `nil` if `id` or `title` is empty after trimming whitespace/newlines or contains control characters.
    public init?(id: String, title: String, keys: KeyCombination) {
        let trimmedId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedId.isEmpty,
              !trimmedTitle.isEmpty,
              !trimmedId.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !trimmedTitle.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            return nil
        }
        self.id = trimmedId
        self.title = trimmedTitle
        self.keys = keys
    }

    /// The bound action the hot path performs.
    public var customAction: CustomAction { CustomAction(title: title, keys: keys, userShortcutID: id) }
}

/// One stored shortcut that never fails to decode.
struct LossyUserShortcut: Decodable {
    let shortcut: UserShortcut?

    init(from decoder: any Decoder) throws {
        guard let value = try? JSONValue(from: decoder),
              case .object(let fields) = value,
              let idVal = fields["id"], case .string(let id) = idVal,
              let titleVal = fields["title"], case .string(let title) = titleVal,
              case .value(let keys) = ShortcutFieldDecoder.decode(fields["shortcut"]) else {
            self.shortcut = nil
            return
        }
        self.shortcut = UserShortcut(id: id, title: title, keys: keys)
    }
}

/// Encoded form, same `shortcut` schema as profile JSON.
struct EncodedUserShortcut: Encodable, Equatable {
    struct Keys: Encodable, Equatable {
        let key: String
        let modifiers: [String]
    }

    let id: String
    let title: String
    let shortcut: Keys

    init(_ shortcut: UserShortcut) {
        self.id = shortcut.id
        self.title = shortcut.title
        self.shortcut = Keys(key: shortcut.keys.key.jsonName, modifiers: shortcut.keys.modifiers.names)
    }
}
