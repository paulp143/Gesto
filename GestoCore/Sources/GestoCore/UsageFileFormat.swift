import Foundation

public enum UsageFileError: Error, Equatable, Sendable {
    /// Not a JSON object, or a required top-level field is missing or has the wrong type.
    case malformed
    case unsupportedFormat(Int)
    case yearMismatch(expected: Int, found: Int)
}

/// Codec for the yearly usage file `usage-YYYY.json` (issue #215).
///
/// Format 1 stores each distinct string once in a table and each counter as a row of integers:
/// `{"format":1,"year":2027,"gestures":["l","ul",""],"actions":["builtIn:back"],"apps":[...],"sites":[],
///   "days":{"01-05":[[gestureIndex, actionIndex, appIndex or -1, -1, count]]}}`.
/// Versions up to 1.5.0 counted website domains in `sites` and named them with the fourth number of a row.
/// Domains are no longer kept: reading drops them and writing leaves the table empty with index -1, which
/// those versions still read.
/// A gesture is a string of `u`, `d`, `l`, `r`; the empty string is `Gesture.empty` (ring launches).
public enum UsageFileFormat {
    public static let currentFormat = 1

    public static func fileName(year: Int) -> String {
        "usage-\(year).json"
    }

    /// The year of a file name such as "usage-2027.json", `nil` for any other name, including years outside
    /// 1970...9999 (the days a file can hold) and spellings such as "usage-02027.json".
    public static func year(fromFileName name: String) -> Int? {
        let prefix = "usage-"
        let suffix = ".json"
        guard name.hasPrefix(prefix), name.hasSuffix(suffix), name.count > prefix.count + suffix.count else { return nil }
        let digits = name.dropFirst(prefix.count).dropLast(suffix.count)
        guard let year = Int(digits), (1970...9999).contains(year), fileName(year: year) == name else { return nil }
        return year
    }

    /// Deterministic output: sorted tables, sorted rows, sorted object keys.
    public static func encode(_ usage: UsageYear) throws -> Data {
        let keys = Array(usage.counts.keys)
        let gestures = Set(keys.map { encodeGesture($0.gesture) }).sorted()
        let actions = Set(keys.map { $0.action.storageKey }).sorted()
        let apps = Set(keys.compactMap(\.bundleIdentifier)).sorted()
        let gestureIndex = indexMap(gestures)
        let actionIndex = indexMap(actions)
        let appIndex = indexMap(apps)

        var days: [String: [[Int]]] = [:]
        for key in keys {
            // Every key is in its table by construction, so the lookups cannot fail.
            let row = [
                gestureIndex[encodeGesture(key.gesture)]!,
                actionIndex[key.action.storageKey]!,
                key.bundleIdentifier.map { appIndex[$0]! } ?? -1,
                -1,
                usage.counts[key]!,
            ]
            days[String(format: "%02d-%02d", key.day.month, key.day.day), default: []].append(row)
        }
        for dayKey in days.keys {
            days[dayKey]?.sort { $0.lexicographicallyPrecedes($1) }
        }

        let file = FileOut(format: currentFormat, year: usage.year, gestures: gestures, actions: actions,
                           apps: apps, sites: [], days: days)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    /// Strict at the top level (format, year, tables), lossy per row: a row with a bad index,
    /// a non-positive count, an impossible day or an unknown gesture letter is skipped, the rest is kept.
    public static func decode(_ data: Data, expectedYear: Int) throws -> UsageYear {
        let decoder = JSONDecoder()
        let header: FileHeader
        do {
            header = try decoder.decode(FileHeader.self, from: data)
        } catch {
            throw UsageFileError.malformed
        }
        guard header.format == currentFormat else {
            throw UsageFileError.unsupportedFormat(header.format)
        }
        guard header.year == expectedYear else {
            throw UsageFileError.yearMismatch(expected: expectedYear, found: header.year)
        }
        let body: FileBody
        do {
            body = try decoder.decode(FileBody.self, from: data)
        } catch {
            throw UsageFileError.malformed
        }

        var usage = UsageYear(year: expectedYear)
        for (dayKey, rows) in body.days {
            guard let day = parseDay(dayKey, year: expectedYear) else { continue }
            for row in rows {
                guard let values = row.values, let key = key(from: values, day: day, body: body) else { continue }
                usage.add([key: values[4]])
            }
        }
        return usage
    }

    /// `true` if `data` is a JSON object whose `sites` table still holds domains. Does not check anything
    /// else; `decode` does that.
    static func holdsSites(_ data: Data) -> Bool {
        guard let table = try? JSONDecoder().decode(SiteTable.self, from: data) else { return false }
        return !table.sites.isEmpty
    }

    // MARK: - Helpers

    private static func indexMap(_ values: [String]) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: values.enumerated().map { ($0.element, $0.offset) })
    }

    /// `nil` for a row that must be skipped: wrong length, index out of range, bad gesture letter or count.
    private static func key(from values: [Int], day: UsageDay, body: FileBody) -> UsageKey? {
        guard values.count == 5, values[4] > 0,
              body.gestures.indices.contains(values[0]),
              body.actions.indices.contains(values[1]),
              let gesture = decodeGesture(body.gestures[values[0]]) else { return nil }
        let app = optionalEntry(values[2], in: body.apps)
        // The domain is checked like every table reference, then dropped.
        guard app != .invalid, optionalEntry(values[3], in: body.sites) != .invalid else { return nil }
        return UsageKey(day: day, gesture: gesture, action: UsageAction(storageKey: body.actions[values[1]]),
                        bundleIdentifier: app.string)
    }

    /// Lookup of an optional table entry: index -1 means no value, any other index must be valid.
    private static func optionalEntry(_ index: Int, in table: [String]) -> OptionalEntry {
        if index == -1 { return .absent }
        guard table.indices.contains(index) else { return .invalid }
        return .present(table[index])
    }

    /// Exactly "MM-DD" (two ASCII digits each) in the given year, `nil` for any other form or a day that does not
    /// exist in that year. The encoder writes only this form, so "1-5" or "+1-05" is never a valid key; accepting
    /// it would let two spellings of one day count separately.
    private static func parseDay(_ dayKey: String, year: Int) -> UsageDay? {
        let characters = Array(dayKey)
        guard characters.count == 5, characters[2] == "-",
              [0, 1, 3, 4].allSatisfy({ characters[$0].isASCII && characters[$0].isNumber }),
              let month = Int(String(characters[0...1])), let day = Int(String(characters[3...4])) else { return nil }
        return UsageDay(year: year, month: month, day: day)
    }

    private static func encodeGesture(_ gesture: Gesture) -> String {
        String(gesture.directions.map(letter(for:)))
    }

    /// `nil` for any letter other than u, d, l, r.
    private static func decodeGesture(_ text: String) -> Gesture? {
        if text.isEmpty { return Gesture.empty }
        var directions: [Direction] = []
        for character in text {
            switch character {
            case "u": directions.append(.up)
            case "d": directions.append(.down)
            case "l": directions.append(.left)
            case "r": directions.append(.right)
            default: return nil
            }
        }
        return Gesture(directions)
    }

    private static func letter(for direction: Direction) -> Character {
        switch direction {
        case .up: "u"
        case .down: "d"
        case .left: "l"
        case .right: "r"
        }
    }
}

/// One optional table reference of a row: no value (index -1), a value, or an index outside the table.
private enum OptionalEntry: Equatable {
    case absent
    case present(String)
    case invalid

    var string: String? {
        if case .present(let value) = self { return value }
        return nil
    }
}

private struct SiteTable: Decodable {
    let sites: [String]
}

private struct FileHeader: Decodable {
    let format: Int
    let year: Int
}

/// Decoding side: each row is read on its own, so one bad row cannot fail the file.
private struct FileBody: Decodable {
    let format: Int
    let year: Int
    let gestures: [String]
    let actions: [String]
    let apps: [String]
    let sites: [String]
    let days: [String: [LossyRow]]
}

private struct LossyRow: Decodable {
    let values: [Int]?

    init(from decoder: any Decoder) throws {
        values = try? decoder.singleValueContainer().decode([Int].self)
    }
}

/// Encoding side.
private struct FileOut: Encodable {
    let format: Int
    let year: Int
    let gestures: [String]
    let actions: [String]
    let apps: [String]
    let sites: [String]
    let days: [String: [[Int]]]
}
