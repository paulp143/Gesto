import Foundation

/// File-backed `UsageStore`: one `usage-YYYY.json` per year in `directory` (issue #215).
///
/// Writes are atomic per file. A corrupt file is moved to `usage-YYYY.json.corrupt` (an older copy
/// is replaced) and the merge starts that year fresh, so the data is never silently overwritten.
public struct DirectoryUsageStore: UsageStore {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func merge(_ increments: [UsageKey: Int]) throws {
        var byYear: [Int: [UsageKey: Int]] = [:]
        for (key, count) in increments {
            byYear[key.day.year, default: [:]][key] = count
        }
        for year in byYear.keys.sorted() {
            var usage = try loadForMerge(year: year)
            usage.add(byYear[year] ?? [:])
            let data = try UsageFileFormat.encode(usage)
            try createDirectoryIfNeeded()
            try data.write(to: fileURL(year: year), options: .atomic)
        }
    }

    public func load(year: Int) throws -> UsageYear {
        let url = fileURL(year: year)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return UsageYear(year: year)
        }
        return try UsageFileFormat.decode(try Data(contentsOf: url), expectedYear: year)
    }

    public func years() throws -> [Int] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        return names.compactMap(UsageFileFormat.year(fromFileName:)).sorted()
    }

    public func earliestDay() throws -> UsageDay? {
        // Years are ascending, so the first year with a readable count holds the earliest day.
        for year in try years() {
            if let day = try? load(year: year).earliestDay {
                return day
            }
        }
        return nil
    }

    public func deleteAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) where Self.ownsFile(name) {
            try FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    // MARK: - Helpers

    private func fileURL(year: Int) -> URL {
        directory.appendingPathComponent(UsageFileFormat.fileName(year: year))
    }

    /// The counts of `year` for a merge. A corrupt file is moved aside and replaced by an empty year.
    private func loadForMerge(year: Int) throws -> UsageYear {
        do {
            return try load(year: year)
        } catch is UsageFileError {
            let source = fileURL(year: year)
            let corrupt = source.appendingPathExtension("corrupt")
            try? FileManager.default.removeItem(at: corrupt)
            try FileManager.default.moveItem(at: source, to: corrupt)
            return UsageYear(year: year)
        }
    }

    private func createDirectoryIfNeeded() throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    /// `usage-YYYY.json` and its `.corrupt` copy; any other name is left alone.
    private static func ownsFile(_ name: String) -> Bool {
        let base = name.hasSuffix(".corrupt") ? String(name.dropLast(".corrupt".count)) : name
        return UsageFileFormat.year(fromFileName: base) != nil
    }
}
