import Foundation // `JSONDecoder` conformance and `trimmingCharacters`. Available on all platforms via swift-corelibs-foundation.

/// Untyped JSON tree, decoded with `JSONDecoder`. Used by `ProfileDecoder`.
enum JSONValue: Decodable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }
}

/// A value or the reason it is invalid. Not `Result`, because the reason is not an `Error`.
enum Checked<Value> {
    case value(Value)
    case failure(ProfileLoadError.Reason)
}

/// Validation of the `"shortcut"` field, used by `ProfileDecoder`.
enum ShortcutFieldDecoder {
    /// Validates a `"shortcut"` value in schema order (object, key, modifiers, command or control
    /// modifier) and stops at the first problem. The title is checked by the caller.
    /// `key` is one supported character or a `SpecialKey` raw value such as "leftArrow" (issue #76).
    static func decode(_ value: JSONValue?) -> Checked<KeyCombination> {
        guard let value else { return .failure(.missingField("shortcut")) }
        guard case .object(let shortcut) = value else {
            return .failure(.wrongType(field: "shortcut", expected: "an object"))
        }
        guard let keyValue = shortcut["key"] else { return .failure(.missingField("shortcut.key")) }
        guard case .string(let keyString) = keyValue else {
            return .failure(.wrongType(field: "shortcut.key", expected: "a string"))
        }
        guard let key = ShortcutKey(jsonName: keyString) else {
            return .failure(.unsupportedKey(keyString))
        }
        guard let modifiersValue = shortcut["modifiers"] else { return .failure(.missingField("shortcut.modifiers")) }
        let wrongModifiers = ProfileLoadError.Reason.wrongType(
            field: "shortcut.modifiers",
            expected: "an array of modifier names"
        )
        guard case .array(let items) = modifiersValue else { return .failure(wrongModifiers) }
        var modifiers = ShortcutModifiers()
        for item in items {
            guard case .string(let name) = item else { return .failure(wrongModifiers) }
            guard let modifier = ShortcutModifiers.named(name) else { return .failure(.unknownModifier(name)) }
            modifiers.insert(modifier)
        }
        guard let keys = KeyCombination(key: key, modifiers: modifiers) else {
            // Also reached by Space or Tab without ⌘ or ⌃ (issue #76).
            return .failure(.missingCommandModifier)
        }
        return .value(keys)
    }
}
