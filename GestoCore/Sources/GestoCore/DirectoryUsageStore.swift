import Foundation

/// Raised by `UsageStore.merge` when some counts could not be written (issue #215). `unwritten` holds
/// exactly the increments that are not on disk yet, so the caller can keep them without counting
/// anything twice; counts of other years in the same batch may already be written.
public struct UsageWriteFailure: Error {
    public let unwritten: [UsageKey: Int]
    /// The first error that occurred, for logging its type.
    public let underlying: any Error

    public init(unwritten: [UsageKey: Int], underlying: any Error) {
        self.unwritten = unwritten
        self.underlying = underlying
    }
}

/// File-backed `UsageStore`: one `usage-YYYY.json` per year in `directory` (issue #215).
///
/// Writes are atomic per file, the files are readable by the owner only and the folder is excluded from
/// backups where the platform supports it. A file that is not valid JSON of the format is moved to
/// `usage-YYYY.json.corrupt` (or `.corrupt-N`; no copy is ever overwritten) and the year starts fresh.
/// A file of a newer format or for another year is left untouched and the merge for that year fails, so a
/// downgrade never destroys newer data.
public struct DirectoryUsageStore: UsageStore {
    /// Largest file that is read. A bigger file cannot come from this app and is treated as corrupt.
    public static let defaultMaximumFileSize = 16 * 1024 * 1024
    /// Number of moved-aside copies kept per year; the last one is replaced after that.
    private static let maximumQuarantineCopies = 1000

    public let directory: URL
    public let maximumFileSize: Int

    public init(directory: URL, maximumFileSize: Int = DirectoryUsageStore.defaultMaximumFileSize) {
        self.directory = directory
        self.maximumFileSize = maximumFileSize
    }

    public func merge(_ increments: [UsageKey: Int]) throws {
        var byYear: [Int: [UsageKey: Int]] = [:]
        for (key, count) in increments {
            byYear[key.day.year, default: [:]][key] = count
        }
        var unwritten: [UsageKey: Int] = [:]
        var firstError: (any Error)?
        // Every year is tried, so one bad file does not hold back the others.
        for year in byYear.keys.sorted() {
            let batch = byYear[year] ?? [:]
            do {
                try merge(batch, intoYear: year)
            } catch {
                unwritten.merge(batch) { first, _ in first }
                firstError = firstError ?? error
            }
        }
        if let firstError {
            throw UsageWriteFailure(unwritten: unwritten, underlying: firstError)
        }
    }

    public func load(year: Int) throws -> UsageYear {
        let url = fileURL(year: year)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return UsageYear(year: year)
        }
        return try UsageFileFormat.decode(try contents(of: url), expectedYear: year)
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

    /// Removes every file this store creates: the year files, their moved-aside copies and temporary files of
    /// an interrupted write. Every file is tried; the first error is thrown at the end. Other files stay.
    public func deleteAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        var firstError: (any Error)?
        for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) where Self.ownsFile(name) {
            do {
                try FileManager.default.removeItem(at: directory.appendingPathComponent(name))
            } catch {
                firstError = firstError ?? error
            }
        }
        if let firstError {
            throw firstError
        }
    }

    /// Every year is tried. A file that is not readable as this format stays byte for byte as it is, without
    /// being moved aside; other errors are thrown at the end, the first one.
    public func removeStoredSites() throws {
        var firstError: (any Error)?
        for year in try years() {
            do {
                let data = try contents(of: fileURL(year: year))
                guard UsageFileFormat.holdsSites(data) else { continue }
                // Decoding drops the domains and adds up the rows that only differed by them.
                try write(try UsageFileFormat.decode(data, expectedYear: year))
            } catch is UsageFileError {
                continue
            } catch {
                firstError = firstError ?? error
            }
        }
        if let firstError {
            throw firstError
        }
    }

    // MARK: - Helpers

    /// The bytes of a year file; `UsageFileError.malformed` for a file too big to be one of this app.
    private func contents(of url: URL) throws -> Data {
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size <= maximumFileSize else {
            throw UsageFileError.malformed
        }
        return try Data(contentsOf: url)
    }

    private func fileURL(year: Int) -> URL {
        directory.appendingPathComponent(UsageFileFormat.fileName(year: year))
    }

    private func merge(_ batch: [UsageKey: Int], intoYear year: Int) throws {
        var usage = try loadForMerge(year: year)
        usage.add(batch)
        try write(usage)
    }

    /// Writes one year atomically, readable by the owner only, in a folder excluded from backups.
    private func write(_ usage: UsageYear) throws {
        let data = try UsageFileFormat.encode(usage)
        try createDirectoryIfNeeded()
        let url = fileURL(year: usage.year)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// The counts of `year` for a merge. Only a file that is not valid JSON of the format is moved aside;
    /// a newer format, another year or an I/O error leaves the file as it is and fails the merge.
    private func loadForMerge(year: Int) throws -> UsageYear {
        do {
            return try load(year: year)
        } catch UsageFileError.malformed {
            try moveAside(fileURL(year: year))
            return UsageYear(year: year)
        }
    }

    /// Moves `source` to the first free `.corrupt`, `.corrupt-1`, `.corrupt-2`, ... name.
    private func moveAside(_ source: URL) throws {
        var candidate = source.appendingPathExtension("corrupt")
        var index = 1
        while FileManager.default.fileExists(atPath: candidate.path), index <= Self.maximumQuarantineCopies {
            candidate = URL(fileURLWithPath: source.path + ".corrupt-\(index)")
            index += 1
        }
        // Past the limit the last copy is replaced; before that the name is free and this does nothing.
        try? FileManager.default.removeItem(at: candidate)
        try FileManager.default.moveItem(at: source, to: candidate)
    }

    private func createDirectoryIfNeeded() throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        // A folder that already existed may have been created with looser permissions.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        #if canImport(Darwin)
        // The statistics stay on this Mac and out of Time Machine and other backups.
        var excluded = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? excluded.setResourceValues(values)
        #endif
    }

    /// `usage-YYYY.json` followed by anything (`.corrupt`, `.corrupt-N`, temporary write files); any other name
    /// is left alone.
    private static func ownsFile(_ name: String) -> Bool {
        guard name.hasPrefix("usage-"), let marker = name.range(of: ".json") else { return false }
        return UsageFileFormat.year(fromFileName: String(name[..<marker.upperBound])) != nil
    }
}
