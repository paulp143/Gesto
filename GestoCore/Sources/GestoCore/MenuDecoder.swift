import Foundation

/// Result of decoding one menu file. `layout` is `nil` if and only if a file-level error occurred.
public struct MenuDecodingResult: Sendable, Equatable {
    public let layout: MenuLayout?
    /// In entry order. A submenu's inner errors come right after the submenu's position, followed by
    /// the submenu's own error (e.g. `.emptySubmenu`). A file-level error is last.
    public let errors: [MenuLoadError]
}

/// Decodes menu JSON (format version 1). No file access; never throws (issue #23).
///
/// Every problem becomes a `MenuLoadError` value. A bad entry becomes a gap, so one typo never
/// removes the rest of the menu; a bad file is rejected as a whole.
public enum MenuDecoder {
    public static let formatVersion = 1

    public static func decode(_ data: Data, source: String) -> MenuDecodingResult {
        func rejectFile(_ reason: MenuLoadError.Reason, errors: [MenuLoadError] = []) -> MenuDecodingResult {
            MenuDecodingResult(layout: nil, errors: errors + [MenuLoadError(source: source, reason: reason)])
        }

        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object(let top) = root else {
            return rejectFile(.invalidJSON)
        }
        guard case .number(let version)? = top["formatVersion"], version == Double(formatVersion) else {
            return rejectFile(.unsupportedFormatVersion)
        }
        guard case .array(let entries)? = top["slots"] else {
            return rejectFile(.missingSlots)
        }

        var errors: [MenuLoadError] = []
        var accepted: [MenuDirection: MenuSlot] = [:]
        var firstIndexOfDirection: [MenuDirection: Int] = [:]
        for (index, entry) in entries.enumerated() {
            guard let (direction, slot) = decodeEntry(
                entry, path: [index], isNested: false, source: source, errors: &errors
            ) else { continue }
            if let first = firstIndexOfDirection[direction] {
                errors.append(MenuLoadError(
                    source: source,
                    entryPath: [index],
                    reason: .duplicateDirection(direction, firstEntryIndex: first)
                ))
            } else {
                firstIndexOfDirection[direction] = index
                accepted[direction] = slot
            }
        }
        guard !accepted.isEmpty else {
            return rejectFile(.noValidSlots, errors: errors)
        }
        return MenuDecodingResult(layout: MenuLayout(root: MenuSlots(accepted)), errors: errors)
    }

    /// Decodes one entry. Appends its errors (and, for a submenu, its inner entries' errors) to
    /// `errors` and returns `nil` if the entry must become a gap. Checks in schema order and stops
    /// at the first problem of the entry itself.
    private static func decodeEntry(
        _ entry: JSONValue,
        path: [Int],
        isNested: Bool,
        source: String,
        errors: inout [MenuLoadError]
    ) -> (MenuDirection, MenuSlot)? {
        func reject(_ reason: MenuLoadError.Reason) -> (MenuDirection, MenuSlot)? {
            errors.append(MenuLoadError(source: source, entryPath: path, reason: reason))
            return nil
        }

        guard case .object(let fields) = entry else { return reject(.invalidEntry) }

        switch decodeDirection(fields["direction"]) {
        case .failure(let reason):
            return reject(reason)
        case .value(let direction):
            let present = ["action", "shortcut", "submenu"].filter { fields[$0] != nil }
            guard !present.isEmpty else { return reject(.missingAction) }
            guard present.count == 1 else { return reject(.conflictingAction) }

            let title: String?
            switch decodeTitle(fields["title"]) {
            case .failure(let reason): return reject(reason)
            case .value(let value): title = value
            }

            switch present[0] {
            case "action":
                switch decodeAction(fields["action"]) {
                case .failure(let reason): return reject(reason)
                case .value(let action): return (direction, .entry(MenuEntry(action: action, title: title)))
                }
            case "shortcut":
                guard let title else { return reject(.missingTitle) }
                switch ShortcutFieldDecoder.decode(fields["shortcut"]) {
                case .failure(let reason):
                    return reject(.invalidShortcut(reason))
                case .value(let keys):
                    let action = MenuAction.bound(.custom(CustomAction(title: title, keys: keys)))
                    return (direction, .entry(MenuEntry(action: action, title: title)))
                }
            default:
                return decodeSubmenu(
                    fields["submenu"], title: title, direction: direction,
                    path: path, isNested: isNested, source: source, errors: &errors
                )
            }
        }
    }

    private static func decodeSubmenu(
        _ value: JSONValue?,
        title: String?,
        direction: MenuDirection,
        path: [Int],
        isNested: Bool,
        source: String,
        errors: inout [MenuLoadError]
    ) -> (MenuDirection, MenuSlot)? {
        func reject(_ reason: MenuLoadError.Reason) -> (MenuDirection, MenuSlot)? {
            errors.append(MenuLoadError(source: source, entryPath: path, reason: reason))
            return nil
        }
        guard !isNested else { return reject(.nestedSubmenu) }
        guard let title else { return reject(.missingTitle) }
        guard case .array(let items)? = value else {
            return reject(.wrongType(field: "submenu", expected: "an array of entries"))
        }

        var accepted: [MenuDirection: MenuEntry] = [:]
        var firstIndexOfDirection: [MenuDirection: Int] = [:]
        for (index, item) in items.enumerated() {
            let innerPath = path + [index]
            guard let (innerDirection, slot) = decodeEntry(
                item, path: innerPath, isNested: true, source: source, errors: &errors
            ), case .entry(let innerEntry) = slot else { continue }
            if let first = firstIndexOfDirection[innerDirection] {
                errors.append(MenuLoadError(
                    source: source,
                    entryPath: innerPath,
                    reason: .duplicateDirection(innerDirection, firstEntryIndex: first)
                ))
            } else {
                firstIndexOfDirection[innerDirection] = index
                accepted[innerDirection] = innerEntry
            }
        }
        guard !accepted.isEmpty else { return reject(.emptySubmenu) }
        return (direction, .submenu(MenuSubmenu(title: title, entries: MenuSlots(accepted))))
    }

    /// A value or the menu reason it is invalid. Not `Result`, because the reason is not an `Error`.
    private enum Step<Value> {
        case value(Value)
        case failure(MenuLoadError.Reason)
    }

    private static func decodeDirection(_ value: JSONValue?) -> Step<MenuDirection> {
        guard let value else { return .failure(.missingField("direction")) }
        guard case .string(let name) = value else {
            return .failure(.wrongType(field: "direction", expected: "a string"))
        }
        guard let direction = MenuDirection(rawValue: name) else { return .failure(.unknownDirection(name)) }
        return .value(direction)
    }

    /// `nil` if the field is absent. A present title must be a string with visible characters.
    private static func decodeTitle(_ value: JSONValue?) -> Step<String?> {
        guard let value else { return .value(nil) }
        guard case .string(let raw) = value else {
            return .failure(.wrongType(field: "title", expected: "a string"))
        }
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return .failure(.missingTitle) }
        return .value(title)
    }

    /// A built-in action (never `openAppMenu`) or a system function, by its JSON name.
    private static func decodeAction(_ value: JSONValue?) -> Step<MenuAction> {
        guard case .string(let name)? = value else {
            return .failure(.wrongType(field: "action", expected: "a string"))
        }
        if name == GestureAction.openAppMenu.rawValue { return .failure(.actionNotAllowed(name)) }
        if let action = GestureAction(rawValue: name) { return .value(.bound(.builtIn(action))) }
        if let function = SystemFunction(rawValue: name) { return .value(.system(function)) }
        return .failure(.unknownAction(name))
    }
}
