import Foundation

/// Result of decoding one profile file. `profile` is `nil` if and only if a file-level error occurred.
public struct ProfileDecodingResult: Sendable, Equatable {
    public let profile: ActionProfile?
    /// In entry order; at most one error per entry, plus at most one file-level error.
    public let errors: [ProfileLoadError]
}

/// Decodes profile JSON (format version 1). No file access; never throws (issue #11).
public enum ProfileDecoder {
    public static let formatVersion = 1

    public static func decode(
        _ data: Data,
        source: String,
        maximumDirections: Int = RecognizerConfiguration.defaultMaximumDirections
    ) -> ProfileDecodingResult {
        func rejectFile(_ reason: ProfileLoadError.Reason) -> ProfileDecodingResult {
            ProfileDecodingResult(profile: nil, errors: [ProfileLoadError(source: source, reason: reason)])
        }

        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object(let top) = root else {
            return rejectFile(.invalidJSON)
        }
        guard case .number(let version)? = top["formatVersion"], version == Double(formatVersion) else {
            return rejectFile(.unsupportedFormatVersion)
        }
        guard case .string(let rawIdentifier)? = top["bundleIdentifier"] else {
            return rejectFile(.missingBundleIdentifier)
        }
        let identifier = rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty else {
            return rejectFile(.missingBundleIdentifier)
        }
        guard case .array(let entries)? = top["bindings"] else {
            return rejectFile(.missingBindings)
        }

        var accepted: [Gesture: BoundAction] = [:]
        var firstIndexOfGesture: [Gesture: Int] = [:]
        var errors: [ProfileLoadError] = []
        for (index, entry) in entries.enumerated() {
            switch decodeEntry(entry, maximumDirections: maximumDirections) {
            case .rejected(let reason):
                errors.append(ProfileLoadError(source: source, entryIndex: index, reason: reason))
            case .accepted(let gesture, let action):
                if let first = firstIndexOfGesture[gesture] {
                    errors.append(ProfileLoadError(
                        source: source,
                        entryIndex: index,
                        reason: .duplicateGesture(gesture: gesture, firstEntryIndex: first)
                    ))
                } else {
                    firstIndexOfGesture[gesture] = index
                    accepted[gesture] = action
                }
            }
        }
        let profile = ActionProfile(
            bundleIdentifier: identifier,
            source: source,
            bindings: ActionBindings(accepted)
        )
        return ProfileDecodingResult(profile: profile, errors: errors)
    }

    private enum EntryResult {
        case accepted(Gesture, BoundAction)
        case rejected(ProfileLoadError.Reason)
    }

    /// A value or the reason it is invalid. Not `Result`, because the reason is not an `Error`.
    private enum Checked<Value> {
        case value(Value)
        case failure(ProfileLoadError.Reason)
    }

    /// Checks one entry in schema order and stops at the first problem.
    private static func decodeEntry(_ entry: JSONValue, maximumDirections: Int) -> EntryResult {
        guard case .object(let fields) = entry else {
            return .rejected(.invalidEntry)
        }
        switch decodeGesture(fields["gesture"], maximumDirections: maximumDirections) {
        case .failure(let reason):
            return .rejected(reason)
        case .value(let gesture):
            if let action = decodeAction(fields) {
                return .accepted(gesture, action)
            }
            return .rejected(decodeActionError(fields))
        }
    }

    private static func decodeGesture(
        _ value: JSONValue?,
        maximumDirections: Int
    ) -> Checked<Gesture> {
        guard let value else { return .failure(.missingField("gesture")) }
        let wrongType = ProfileLoadError.Reason.wrongType(field: "gesture", expected: "an array of direction names")
        guard case .array(let items) = value else { return .failure(wrongType) }
        var names: [String] = []
        for item in items {
            guard case .string(let name) = item else { return .failure(wrongType) }
            names.append(name)
        }
        guard !names.isEmpty else { return .failure(.emptyGesture) }
        var directions: [Direction] = []
        for name in names {
            guard let direction = Direction(rawValue: name) else { return .failure(.unknownDirection(name)) }
            directions.append(direction)
        }
        for index in directions.indices.dropFirst() where directions[index] == directions[index - 1] {
            return .failure(.repeatedDirection(directions[index]))
        }
        guard directions.count <= max(1, maximumDirections) else {
            return .failure(.gestureTooLong(count: directions.count, maximum: max(1, maximumDirections)))
        }
        return .value(Gesture(directions))
    }

    /// The bound action of an entry, or `nil` if the entry is invalid (see `decodeActionError`).
    private static func decodeAction(_ fields: [String: JSONValue]) -> BoundAction? {
        if case .string(let name)? = fields["action"], fields["shortcut"] == nil,
           let action = GestureAction(rawValue: name), fields["title"] == nil {
            return .builtIn(action)
        }
        if fields["action"] == nil, case .object(let shortcut)? = fields["shortcut"],
           case .string(let rawTitle)? = fields["title"],
           let custom = customAction(title: rawTitle, shortcut: shortcut) {
            return .custom(custom)
        }
        return nil
    }

    /// Builds a validated custom action, or `nil` if any field is invalid.
    private static func customAction(title rawTitle: String, shortcut: [String: JSONValue]) -> CustomAction? {
        guard case .string(let keyString)? = shortcut["key"], keyString.count == 1,
              let key = keyString.first, KeyCombination.isSupportedKey(key),
              case .array(let items)? = shortcut["modifiers"] else {
            return nil
        }
        var modifiers = ShortcutModifiers()
        for item in items {
            guard case .string(let name) = item, let modifier = ShortcutModifiers.named(name) else { return nil }
            modifiers.insert(modifier)
        }
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let keys = KeyCombination(key: key, modifiers: modifiers) else { return nil }
        return CustomAction(title: title, keys: keys)
    }

    /// The reason an entry without a valid action is rejected. Only called after `decodeAction` returned `nil`.
    private static func decodeActionError(_ fields: [String: JSONValue]) -> ProfileLoadError.Reason {
        switch (fields["action"], fields["shortcut"]) {
        case (.some, .some):
            return .conflictingAction
        case (nil, nil):
            return .missingAction
        case (.some, nil):
            return actionFieldError(fields)
        case (nil, .some):
            return shortcutFieldError(fields)
        }
    }

    private static func actionFieldError(_ fields: [String: JSONValue]) -> ProfileLoadError.Reason {
        guard case .string(let name)? = fields["action"] else {
            return .wrongType(field: "action", expected: "a string")
        }
        guard GestureAction(rawValue: name) != nil else {
            return .unknownAction(name)
        }
        return .unexpectedTitle
    }

    private static func shortcutFieldError(_ fields: [String: JSONValue]) -> ProfileLoadError.Reason {
        guard case .object(let shortcut)? = fields["shortcut"] else {
            return .wrongType(field: "shortcut", expected: "an object")
        }
        guard let keyValue = shortcut["key"] else { return .missingField("shortcut.key") }
        guard case .string(let keyString) = keyValue else {
            return .wrongType(field: "shortcut.key", expected: "a string")
        }
        guard keyString.count == 1, let key = keyString.first, KeyCombination.isSupportedKey(key) else {
            return .unsupportedKey(keyString)
        }
        guard let modifiersValue = shortcut["modifiers"] else { return .missingField("shortcut.modifiers") }
        let wrongModifiers = ProfileLoadError.Reason.wrongType(
            field: "shortcut.modifiers",
            expected: "an array of modifier names"
        )
        guard case .array(let items) = modifiersValue else { return wrongModifiers }
        var modifiers = ShortcutModifiers()
        for item in items {
            guard case .string(let name) = item else { return wrongModifiers }
            guard let modifier = ShortcutModifiers.named(name) else { return .unknownModifier(name) }
            modifiers.insert(modifier)
        }
        guard KeyCombination(key: key, modifiers: modifiers) != nil else { return .missingCommandModifier }
        // Every other shortcut field is valid here, so only the title can still be wrong.
        switch fields["title"] {
        case nil, .string(_)?:
            return .missingTitle
        default:
            return .wrongType(field: "title", expected: "a string")
        }
    }
}

/// Untyped JSON tree, decoded with `JSONDecoder`. Private to this file.
private enum JSONValue: Decodable {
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
