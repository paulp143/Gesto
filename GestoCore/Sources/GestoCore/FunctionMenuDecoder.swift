import Foundation

/// Decodes the optional `menu` section of a profile (issue #319). Never rejects the file: a menu error skips
/// only its entry, and a `menu` that is not an array is ignored with one non-fatal error.
enum FunctionMenuDecoder {
    /// `menu` is `nil` if the key is absent, `null` or not an array (the last also reports an error).
    /// A valid array gives a non-nil menu, even if every entry is invalid.
    static func decode(_ value: JSONValue?, source: String) -> (menu: [FunctionMenuEntry]?, errors: [ProfileLoadError]) {
        switch value {
        case nil, .null?:
            return (nil, [])
        case .array(let items)?:
            var entries: [FunctionMenuEntry] = []
            var errors: [ProfileLoadError] = []
            for (index, item) in items.enumerated() {
                if index == FunctionMenuEntry.maximumCount {
                    errors.append(ProfileLoadError(
                        source: source,
                        entryIndex: index,
                        section: .menu,
                        reason: .tooManyMenuEntries(maximum: FunctionMenuEntry.maximumCount)
                    ))
                    break
                }
                switch decodeEntry(item) {
                case .value(let entry):
                    entries.append(entry)
                case .failure(let reason):
                    errors.append(ProfileLoadError(source: source, entryIndex: index, section: .menu, reason: reason))
                }
            }
            return (entries, errors)
        default:
            let reason = ProfileLoadError.Reason.wrongType(field: "menu", expected: "an array of objects")
            return (nil, [ProfileLoadError(source: source, section: .menu, reason: reason)])
        }
    }

    /// Checks one entry in schema order (object, title, icon, shortcut) and stops at the first problem.
    private static func decodeEntry(_ item: JSONValue) -> Checked<FunctionMenuEntry> {
        guard case .object(let fields) = item else { return .failure(.invalidEntry) }

        let title: String
        switch fields["title"] {
        case nil:
            return .failure(.missingField("title"))
        case .string(let raw)?:
            title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        default:
            return .failure(.wrongType(field: "title", expected: "a string"))
        }
        guard !title.isEmpty else { return .failure(.missingTitle) }

        let icon: String?
        switch fields["icon"] {
        case nil, .null?:
            icon = nil
        case .string(let raw)?:
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            icon = trimmed.isEmpty ? nil : trimmed
        default:
            return .failure(.wrongType(field: "icon", expected: "a string"))
        }

        switch ShortcutFieldDecoder.decode(fields["shortcut"]) {
        case .failure(let reason):
            return .failure(reason)
        case .value(let keys):
            return .value(FunctionMenuEntry(title: title, icon: icon, keys: keys))
        }
    }
}
