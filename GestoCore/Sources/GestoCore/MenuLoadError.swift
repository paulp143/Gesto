/// A problem in a menu file. File-level errors (`entryPath == nil`) reject the whole file;
/// entry errors turn only that entry into a gap. Never thrown; collected and reported (issue #23).
public struct MenuLoadError: Error, Sendable, Equatable, CustomStringConvertible {
    public enum Reason: Sendable, Equatable, CustomStringConvertible {
        // File level: the whole file is rejected (a user file then falls back to the bundled default).
        case unreadableFile
        case invalidJSON
        case unsupportedFormatVersion
        /// "slots" is missing or not an array.
        case missingSlots
        /// Every entry of the file was rejected.
        case noValidSlots

        // Entry level: only the entry becomes a gap.
        case invalidEntry
        case missingField(String)
        case wrongType(field: String, expected: String)
        case unknownDirection(String)
        case duplicateDirection(MenuDirection, firstEntryIndex: Int)
        /// None of "action", "shortcut" and "submenu" is present.
        case missingAction
        /// More than one of "action", "shortcut" and "submenu" is present.
        case conflictingAction
        case unknownAction(String)
        /// A known action that must not appear in the menu (`openAppMenu`).
        case actionNotAllowed(String)
        /// A shortcut or submenu without a non-empty title.
        case missingTitle
        case invalidShortcut(ProfileLoadError.Reason)
        case nestedSubmenu
        case emptySubmenu

        public var description: String {
            switch self {
            case .unreadableFile:
                "file could not be read"
            case .invalidJSON:
                "not valid JSON or the top level is not an object"
            case .unsupportedFormatVersion:
                "formatVersion must be 1"
            case .missingSlots:
                "slots is missing or not an array"
            case .noValidSlots:
                "no valid slot; the file is ignored"
            case .invalidEntry:
                "entry is not a JSON object"
            case .missingField(let field):
                "\(field) is missing"
            case .wrongType(let field, let expected):
                "\(field) must be \(expected)"
            case .unknownDirection(let name):
                "unknown direction \"\(Self.shortened(name))\" (known: \(MenuDirection.allCases.map(\.rawValue).joined(separator: ", ")))"
            case .duplicateDirection(let direction, let firstEntryIndex):
                "direction \"\(direction.rawValue)\" is already used by entry \(firstEntryIndex)"
            case .missingAction:
                "entry needs one of action, shortcut or submenu"
            case .conflictingAction:
                "entry has more than one of action, shortcut and submenu; use one"
            case .unknownAction(let name):
                "unknown action \"\(Self.shortened(name))\" (known: \(Self.knownActionNames.joined(separator: ", ")))"
            case .actionNotAllowed(let name):
                "action \"\(Self.shortened(name))\" is not allowed in the menu"
            case .missingTitle:
                "a shortcut or submenu needs a non-empty title"
            case .invalidShortcut(let reason):
                reason.description
            case .nestedSubmenu:
                "submenus cannot be nested"
            case .emptySubmenu:
                "submenu has no valid entries"
            }
        }

        /// Longest echoed piece of file content. Names come from the user's file and end up in the log.
        static let maxEchoedLength = 40

        /// `text` cut to `maxEchoedLength` characters, with an ellipsis if it was longer.
        static func shortened(_ text: String) -> String {
            text.count <= maxEchoedLength ? text : String(text.prefix(maxEchoedLength)) + "…"
        }

        /// Built-in actions a menu may use (all but `openAppMenu`), then the system functions.
        static var knownActionNames: [String] {
            GestureAction.allCases.filter { $0 != .openAppMenu }.map(\.rawValue)
                + SystemFunction.allCases.map(\.rawValue)
        }
    }

    /// File name only, e.g. "menu.json" or "default.json". Never a path.
    public let source: String
    /// Position of the entry: `[2]` is slots[2], `[0, 3]` is slots[0].submenu[3]. `nil` for file-level errors.
    public let entryPath: [Int]?
    public let reason: Reason

    public init(source: String, entryPath: [Int]? = nil, reason: Reason) {
        self.source = source
        self.entryPath = entryPath
        self.reason = reason
    }

    /// `true` if the whole file was rejected.
    public var isFatal: Bool { entryPath == nil }

    /// "<source>: <reason>" or "<source>: slots[0].submenu[3]: <reason>".
    public var description: String {
        guard let entryPath, let first = entryPath.first else {
            return "\(source): \(reason.description)"
        }
        var path = "slots[\(first)]"
        for index in entryPath.dropFirst() {
            path += ".submenu[\(index)]"
        }
        return "\(source): \(path): \(reason.description)"
    }
}
