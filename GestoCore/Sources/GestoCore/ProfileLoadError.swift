/// A problem in a profile file. File-level errors in `bindings` (`entryIndex == nil`) reject the whole file;
/// entry errors skip only that entry. Errors in the optional `menu` section never reject the file (issue #319).
/// Never thrown; collected and reported (issue #11).
public struct ProfileLoadError: Error, Sendable, Equatable, CustomStringConvertible {
    /// The part of the file the error is in.
    public enum Section: Sendable, Equatable {
        case bindings
        case menu
    }

    public enum Reason: Sendable, Equatable, CustomStringConvertible {
        // File level: the whole file is rejected.
        case unreadableFile
        case invalidJSON
        case unsupportedFormatVersion
        case missingBundleIdentifier
        case missingBindings
        case duplicateBundleIdentifier(firstSource: String)

        // Entry level: only the entry is skipped.
        case invalidEntry
        case missingField(String)
        case wrongType(field: String, expected: String)
        case emptyGesture
        case unknownDirection(String)
        case repeatedDirection(Direction)
        case gestureTooLong(count: Int, maximum: Int)
        case missingAction
        case conflictingAction
        case unknownAction(String)
        case unexpectedTitle
        case missingTitle
        case unsupportedKey(String)
        case unknownModifier(String)
        case missingCommandModifier
        case duplicateGesture(gesture: Gesture, firstEntryIndex: Int)

        // Menu level: only the menu entry is skipped, or the rest of the menu is ignored (issue #319).
        case tooManyMenuEntries(maximum: Int)

        public var description: String {
            switch self {
            case .unreadableFile:
                "file could not be read"
            case .invalidJSON:
                "not valid JSON or the top level is not an object"
            case .unsupportedFormatVersion:
                "formatVersion must be 1"
            case .missingBundleIdentifier:
                "bundleIdentifier is missing, not a string or empty"
            case .missingBindings:
                "bindings is missing or not an array"
            case .duplicateBundleIdentifier(let firstSource):
                "bundle identifier is already defined in \(firstSource); file ignored"
            case .invalidEntry:
                "entry is not a JSON object"
            case .missingField(let field):
                "\(field) is missing"
            case .wrongType(let field, let expected):
                "\(field) must be \(expected)"
            case .emptyGesture:
                "gesture must contain at least one direction"
            case .unknownDirection(let name):
                "unknown direction \"\(name)\" (known: \(Direction.allCases.map(\.rawValue).joined(separator: ", ")))"
            case .repeatedDirection(let direction):
                "direction \"\(direction.rawValue)\" repeats; neighboring directions must differ"
            case .gestureTooLong(let count, let maximum):
                "gesture has \(count) directions; at most \(maximum) can be recognized"
            case .missingAction:
                "entry needs either action or shortcut"
            case .conflictingAction:
                "entry has both action and shortcut; use one"
            case .unknownAction(let name):
                "unknown action \"\(name)\" (known: \(GestureAction.allCases.map(\.rawValue).joined(separator: ", ")))"
            case .unexpectedTitle:
                "title is only allowed together with shortcut"
            case .missingTitle:
                "a shortcut needs a non-empty title"
            case .unsupportedKey(let key):
                "key \"\(key)\" is not supported; use one lowercase character of a-z, 0-9 or \(KeyCombination.supportedKeys.dropFirst(36)), or one of \(SpecialKey.allCases.map(\.rawValue).joined(separator: ", "))"
            case .unknownModifier(let name):
                "unknown modifier \"\(name)\" (known: \(ShortcutModifiers.knownNames.joined(separator: ", ")))"
            case .missingCommandModifier:
                "shortcut needs command or control"
            case .duplicateGesture(let gesture, let firstEntryIndex):
                "gesture \(gesture.description) is already bound by bindings[\(firstEntryIndex)]"
            case .tooManyMenuEntries(let maximum):
                "more than \(maximum) entries; the rest is ignored"
            }
        }
    }

    /// File name, e.g. "com.example.editor.json".
    public let source: String
    /// 0-based index into "bindings"; `nil` for file-level errors.
    public let entryIndex: Int?
    public let reason: Reason
    /// Where the error is. `.bindings` unless the error belongs to the `menu` section.
    public let section: Section

    public init(source: String, entryIndex: Int? = nil, section: Section = .bindings, reason: Reason) {
        self.source = source
        self.entryIndex = entryIndex
        self.section = section
        self.reason = reason
    }

    /// `true` if the whole file was rejected: a file-level error in `bindings`. Menu errors never are.
    public var isFatal: Bool { section == .bindings && entryIndex == nil }

    /// "<source>: <reason>", "<source>: bindings[<i>]: <reason>", "<source>: menu: <reason>" or
    /// "<source>: menu[<i>]: <reason>".
    public var description: String {
        switch (section, entryIndex) {
        case (.bindings, let index?):
            "\(source): bindings[\(index)]: \(reason.description)"
        case (.bindings, nil):
            "\(source): \(reason.description)"
        case (.menu, let index?):
            "\(source): menu[\(index)]: \(reason.description)"
        case (.menu, nil):
            "\(source): menu: \(reason.description)"
        }
    }
}
