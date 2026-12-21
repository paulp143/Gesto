import Foundation

/// Decodes the optional `menu` section of a profile (issue #319). Never rejects the file: a menu error skips
/// only its entry, and a `menu` that is not an array is ignored with one non-fatal error.
enum FunctionMenuDecoder {
    /// `menu` is `nil` if the key is absent, `null` or not an array (the last also reports an error).
    /// A non-empty array in which no entry is valid also gives `nil`: the menu counts as missing, so the fallback applies.
    /// Only an empty array gives an empty menu, which switches the menu off.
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
            // Only invalid entries: the menu counts as missing, so the bindings fallback applies (issue #324).
            if entries.isEmpty && !items.isEmpty { return (nil, errors) }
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
            title = sanitizedTitle(raw)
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
            icon = isSymbolName(trimmed) ? trimmed : nil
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

    /// The title without control and format characters (NUL, tabs, bidi overrides, line separators), trimmed and cut to
    /// `FunctionMenuEntry.maximumTitleLength`. The title is shown in menus and written into snapshot lines.
    private static func sanitizedTitle(_ raw: String) -> String {
        let removed: Set<Unicode.GeneralCategory> = [.control, .format, .lineSeparator, .paragraphSeparator]
        let kept = raw.unicodeScalars.filter { !removed.contains($0.properties.generalCategory) }
        let text = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(FunctionMenuEntry.maximumTitleLength))
    }

    /// A symbol name: letters, digits, "." and "_" only, so an icon can never carry spaces or markup.
    private static func isSymbolName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= FunctionMenuEntry.maximumIconLength
            && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" }
    }
}
