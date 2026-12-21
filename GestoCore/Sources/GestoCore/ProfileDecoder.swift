import Foundation

/// Result of decoding one profile file. `profile` is `nil` if and only if a file-level error occurred.
public struct ProfileDecodingResult: Sendable, Equatable {
    public let profile: ActionProfile?
    /// In entry order; at most one error per entry, plus at most one file-level error.
    public let errors: [ProfileLoadError]
}

/// Decodes profile JSON (format version 1). No file access; never throws (issue #11).
/// The format reference and the formatVersion rule are in dev-docs/public-interface.md.
/// Each entry in `bindings` may include an optional boolean `enabled` field (default `true`;
/// `false` decodes the entry as an inactive template in `ActionProfile.templates`).
/// The optional `menu` section is decoded by `FunctionMenuDecoder` (issue #319); its errors never reject the file.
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
        var templates: [Gesture: BoundAction] = [:]
        var firstIndexOfGesture: [Gesture: Int] = [:]
        var errors: [ProfileLoadError] = []
        for (index, entry) in entries.enumerated() {
            switch decodeEntry(entry, maximumDirections: maximumDirections) {
            case .rejected(let reason):
                errors.append(ProfileLoadError(source: source, entryIndex: index, reason: reason))
            case .accepted(let gesture, let action, let isEnabled):
                if let first = firstIndexOfGesture[gesture] {
                    errors.append(ProfileLoadError(
                        source: source,
                        entryIndex: index,
                        reason: .duplicateGesture(gesture: gesture, firstEntryIndex: first)
                    ))
                } else {
                    firstIndexOfGesture[gesture] = index
                    if isEnabled {
                        accepted[gesture] = action
                    } else {
                        templates[gesture] = action
                    }
                }
            }
        }
        let menuSection = FunctionMenuDecoder.decode(top["menu"], source: source)
        errors.append(contentsOf: menuSection.errors)
        let profile = ActionProfile(
            bundleIdentifier: identifier,
            source: source,
            bindings: ActionBindings(accepted),
            templates: ActionBindings(templates),
            menu: menuSection.menu
        )
        return ProfileDecodingResult(profile: profile, errors: errors)
    }

    private enum EntryResult {
        case accepted(Gesture, BoundAction, isEnabled: Bool)
        case rejected(ProfileLoadError.Reason)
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
            guard let action = decodeAction(fields) else {
                return .rejected(decodeActionError(fields))
            }
            switch fields["enabled"] {
            case nil:
                return .accepted(gesture, action, isEnabled: true)
            case .bool(let enabled)?:
                return .accepted(gesture, action, isEnabled: enabled)
            default:
                return .rejected(.wrongType(field: "enabled", expected: "a boolean"))
            }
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
        guard case .value(let keys) = ShortcutFieldDecoder.decode(.object(shortcut)) else { return nil }
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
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
        if case .failure(let reason) = ShortcutFieldDecoder.decode(fields["shortcut"]) { return reason }
        // Every other shortcut field is valid here, so only the title can still be wrong.
        switch fields["title"] {
        case nil, .string(_)?:
            return .missingTitle
        default:
            return .wrongType(field: "title", expected: "a string")
        }
    }
}
