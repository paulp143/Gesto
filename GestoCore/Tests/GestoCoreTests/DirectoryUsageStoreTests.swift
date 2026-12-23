import Foundation
import Testing
import GestoCore

@Suite("DirectoryUsageStore")
struct DirectoryUsageStoreTests {
    /// A fresh directory per test, removed again by `body`.
    private static func withTemporaryDirectory(_ body: (URL) throws -> Void) rethrows {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root)
    }

    private static func key(year: Int = 2027, month: Int, day: Int, count: Int = 1) -> (UsageKey, Int) {
        let key = UsageKey(day: UsageDay(year: year, month: month, day: day)!, gesture: Gesture(.left),
                           action: .builtIn(.back), bundleIdentifier: "com.apple.Safari")
        return (key, count)
    }

    @Test("merge creates the directory with mode 0700 and the year file")
    func mergeCreatesDirectoryAndFile() throws {
        try Self.withTemporaryDirectory { root in
            let directory = root.appendingPathComponent("Statistics")
            let store = DirectoryUsageStore(directory: directory)
            let (key, count) = Self.key(month: 1, day: 5)
            try store.merge([key: count])

            let file = directory.appendingPathComponent("usage-2027.json")
            #expect(FileManager.default.fileExists(atPath: file.path))
            let attributes = try FileManager.default.attributesOfItem(atPath: directory.path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        }
    }

    @Test("two merges add up")
    func twoMergesAdd() throws {
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 2])
            try store.merge([key: 3])
            #expect(try store.load(year: 2027).counts[key] == 5)
        }
    }

    @Test("a batch spanning Dec 31 and Jan 1 writes two files")
    func batchAcrossNewYear() throws {
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (last, _) = Self.key(year: 2026, month: 12, day: 31)
            let (first, _) = Self.key(year: 2027, month: 1, day: 1)
            try store.merge([last: 1, first: 1])
            #expect(try store.years() == [2026, 2027])
            #expect(try store.load(year: 2026).counts == [last: 1])
            #expect(try store.load(year: 2027).counts == [first: 1])
        }
    }

    @Test("years are sorted and the earliest day comes from the earliest year")
    func yearsAndEarliestDay() throws {
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (late, _) = Self.key(year: 2027, month: 3, day: 2)
            let (early, _) = Self.key(year: 2026, month: 11, day: 5)
            try store.merge([late: 1, early: 1])
            #expect(try store.years() == [2026, 2027])
            #expect(try store.earliestDay() == UsageDay(year: 2026, month: 11, day: 5))
        }
    }

    @Test("a corrupt file is moved aside and the merge succeeds with the new counts")
    func corruptFileMovedAside() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            try Data("{".utf8).write(to: file)

            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 4])

            let corrupt = root.appendingPathComponent("usage-2027.json.corrupt")
            #expect(try Data(contentsOf: corrupt) == Data("{".utf8))
            #expect(try store.load(year: 2027).counts == [key: 4])
        }
    }

    @Test("load of a corrupt file throws and leaves the file in place")
    func loadCorruptThrows() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            try Data("{".utf8).write(to: file)

            let store = DirectoryUsageStore(directory: root)
            #expect(throws: UsageFileError.malformed) {
                try store.load(year: 2027)
            }
            #expect(FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test("deleteAll removes usage files and corrupt copies, but no other files")
    func deleteAllRemovesOnlyUsageFiles() throws {
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 1])
            try Data("{".utf8).write(to: root.appendingPathComponent("usage-2026.json.corrupt"))
            let notes = root.appendingPathComponent("notes.txt")
            try Data("keep".utf8).write(to: notes)

            try store.deleteAll()

            #expect(try store.years() == [])
            #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("usage-2026.json.corrupt").path))
            #expect(FileManager.default.fileExists(atPath: notes.path))
        }
    }

    @Test("a missing directory counts as empty and deleteAll succeeds")
    func missingDirectoryIsFine() throws {
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root.appendingPathComponent("never-created"))
            #expect(try store.load(year: 2027).isEmpty)
            #expect(try store.years() == [])
            #expect(try store.earliestDay() == nil)
            try store.deleteAll()
        }
    }

    @Test("merge throws when the directory path is a regular file")
    func directoryIsRegularFileThrows() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let blocker = root.appendingPathComponent("Statistics")
            try Data("file".utf8).write(to: blocker)

            let store = DirectoryUsageStore(directory: blocker)
            let (key, _) = Self.key(month: 1, day: 5)
            #expect(throws: (any Error).self) {
                try store.merge([key: 1])
            }
        }
    }
    @Test("a file of a newer format is never moved or overwritten: the merge fails and names the counts")
    func newerFormatFileIsLeftAlone() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            let newer = Data(#"{"format":2,"year":2027,"days":{}}"#.utf8)
            try newer.write(to: file)

            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            do {
                try store.merge([key: 3])
                Issue.record("the merge over a newer format file should have failed")
            } catch let failure as UsageWriteFailure {
                #expect(failure.unwritten == [key: 3])
                #expect(failure.underlying as? UsageFileError == .unsupportedFormat(2))
            }
            #expect(try Data(contentsOf: file) == newer)
            #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("usage-2027.json.corrupt").path))
        }
    }

    @Test("a second corrupt file keeps the first moved-aside copy")
    func secondCorruptFileKeepsFirstCopy() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)

            try Data("first".utf8).write(to: file)
            try store.merge([key: 1])
            try Data("second".utf8).write(to: file)
            try store.merge([key: 1])

            #expect(try Data(contentsOf: root.appendingPathComponent("usage-2027.json.corrupt")) == Data("first".utf8))
            #expect(try Data(contentsOf: root.appendingPathComponent("usage-2027.json.corrupt-1")) == Data("second".utf8))
        }
    }

    @Test("a failed year does not hold back the others and is reported alone")
    func failedYearIsReportedAlone() throws {
        try Self.withTemporaryDirectory { root in
            // A folder where the 2027 file should be makes reading it fail with an I/O error.
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent("usage-2027.json"), withIntermediateDirectories: true
            )
            let store = DirectoryUsageStore(directory: root)
            let (earlier, _) = Self.key(year: 2026, month: 12, day: 31)
            let (later, _) = Self.key(year: 2027, month: 1, day: 1)
            do {
                try store.merge([earlier: 1, later: 2])
                Issue.record("the merge should have reported the 2027 failure")
            } catch let failure as UsageWriteFailure {
                #expect(failure.unwritten == [later: 2])
            }
            #expect(try store.load(year: 2026).counts == [earlier: 1])
        }
    }

    @Test("files are owner-only, and a folder created with looser permissions is tightened")
    func filesAreOwnerOnly() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(
                at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755]
            )
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 1])

            let folder = try FileManager.default.attributesOfItem(atPath: root.path)
            let file = try FileManager.default.attributesOfItem(atPath: root.appendingPathComponent("usage-2027.json").path)
            #expect((folder[.posixPermissions] as? NSNumber)?.intValue == 0o700)
            #expect((file[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        }
    }

    @Test("the earliest day skips a corrupt year, and years ignore copies and foreign names")
    func earliestDaySkipsCorruptYearAndYearsIgnoreForeignNames() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try Data("{".utf8).write(to: root.appendingPathComponent("usage-2026.json"))
            for name in ["usage-2027.json.corrupt", "usage-02027.json", "usage--5.json", "usage-.json", "notes.txt"] {
                try Data("x".utf8).write(to: root.appendingPathComponent(name))
            }
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(year: 2027, month: 3, day: 2)
            try store.merge([key: 1])

            // The corrupt 2026 file is skipped, because it has no readable day; the copies and odd names are no years.
            #expect(try store.years() == [2026, 2027])
            #expect(try store.earliestDay() == UsageDay(year: 2027, month: 3, day: 2))
        }
    }

    @Test("a merge leaves no temporary files behind")
    func mergeLeavesNoTemporaryFiles() throws {
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 1])
            try store.merge([key: 1])
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["usage-2027.json"])
        }
    }

    @Test("a file above the size limit is treated as corrupt")
    func oversizedFileIsMalformed() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try Data(repeating: 0x20, count: 200).write(to: root.appendingPathComponent("usage-2027.json"))
            let store = DirectoryUsageStore(directory: root, maximumFileSize: 100)
            #expect(throws: UsageFileError.malformed) {
                try store.load(year: 2027)
            }
        }
    }

    @Test("deleteAll also removes numbered copies and temporary write files, and keeps other files")
    func deleteAllRemovesCopiesAndTemporaryFiles() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for name in ["usage-2027.json", "usage-2027.json.corrupt", "usage-2027.json.corrupt-3", "usage-2027.json.sb-ab12-cd34"] {
                try Data("x".utf8).write(to: root.appendingPathComponent(name))
            }
            try Data("keep".utf8).write(to: root.appendingPathComponent("notes.txt"))
            try Data("keep".utf8).write(to: root.appendingPathComponent("usage-abc.json"))

            try DirectoryUsageStore(directory: root).deleteAll()

            let left = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
            #expect(left == ["notes.txt", "usage-abc.json"])
        }
    }

    @Test("an unreadable file fails the merge and stays untouched")
    func unreadableFileFailsMerge() throws {
        // Root ignores file permissions, so there is nothing to test as root (the Linux container).
        guard getuid() != 0 else { return }
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 1])
            let file = root.appendingPathComponent("usage-2027.json")
            let before = try Data(contentsOf: file)

            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
            #expect(throws: (any Error).self) {
                try store.merge([key: 1])
            }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)

            #expect(try Data(contentsOf: file) == before)
            #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("usage-2027.json.corrupt").path))
        }
    }

    @Test("a read-only folder is made writable again by the merge and no count is lost")
    func readOnlyFolderIsRepairedByTheMerge() throws {
        // Root ignores folder permissions, so there is nothing to repair as root (the Linux container).
        guard getuid() != 0 else { return }
        try Self.withTemporaryDirectory { root in
            let store = DirectoryUsageStore(directory: root)
            let (key, _) = Self.key(month: 1, day: 5)
            try store.merge([key: 1])

            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)
            try store.merge([key: 1])

            #expect(try store.load(year: 2027).counts == [key: 2])
            let folder = try FileManager.default.attributesOfItem(atPath: root.path)
            #expect((folder[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        }
    }

    // MARK: - Old domains

    private static func fileWithSites(year: Int) -> Data {
        Data(#"{"format":1,"year":\#(year),"gestures":["l"],"actions":["builtIn:back"],"apps":["com.apple.Safari"],"sites":["a.example","b.example"],"days":{"01-05":[[0,0,0,0,3],[0,0,0,1,4]]}}"#.utf8)
    }

    @Test("removing the stored domains rewrites the file without them, readable by the owner only")
    func removeStoredSitesRewritesTheFile() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            try Self.fileWithSites(year: 2027).write(to: file)

            let store = DirectoryUsageStore(directory: root)
            try store.removeStoredSites()

            let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            #expect(!text.contains("example"))
            let (key, _) = Self.key(month: 1, day: 5)
            #expect(try store.load(year: 2027).counts == [key: 7])
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        }
    }

    @Test("a file without domains is not written again")
    func removeStoredSitesLeavesACleanFile() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            // Spacing the encoder never writes, so a rewrite would show.
            let bytes = Data(#"{ "format":1,"year":2027,"gestures":[],"actions":[],"apps":[],"sites":[],"days":{} }"#.utf8)
            try bytes.write(to: file)

            try DirectoryUsageStore(directory: root).removeStoredSites()

            #expect(try Data(contentsOf: file) == bytes)
        }
    }

    @Test("broken and newer files stay byte for byte, and the other years are still cleaned")
    func removeStoredSitesLeavesUnreadableFiles() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let broken = Data(#"{"format":1,"year":2025,"sites":["a.example"],"#.utf8)
            let newer = Data(#"{"format":2,"year":2026,"sites":["a.example"]}"#.utf8)
            try broken.write(to: root.appendingPathComponent("usage-2025.json"))
            try newer.write(to: root.appendingPathComponent("usage-2026.json"))
            try Self.fileWithSites(year: 2027).write(to: root.appendingPathComponent("usage-2027.json"))

            try DirectoryUsageStore(directory: root).removeStoredSites()

            #expect(try Data(contentsOf: root.appendingPathComponent("usage-2025.json")) == broken)
            #expect(try Data(contentsOf: root.appendingPathComponent("usage-2026.json")) == newer)
            let names = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
            #expect(names == ["usage-2025.json", "usage-2026.json", "usage-2027.json"])
            let cleaned = try Data(contentsOf: root.appendingPathComponent("usage-2027.json"))
            #expect(!String(decoding: cleaned, as: UTF8.self).contains("example"))
        }
    }

    @Test("a year that cannot be opened is reported, stays untouched and does not stop the other years")
    func removeStoredSitesReportsAnUnreadableYear() throws {
        // Root ignores file permissions, so there is nothing to test as root (the Linux container).
        guard getuid() != 0 else { return }
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for year in [2025, 2026, 2027] {
                try Self.fileWithSites(year: year).write(to: root.appendingPathComponent("usage-\(year).json"))
            }
            let locked = root.appendingPathComponent("usage-2026.json")
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: locked.path) }

            #expect(throws: (any Error).self) {
                try DirectoryUsageStore(directory: root).removeStoredSites()
            }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: locked.path)

            #expect(try Data(contentsOf: locked) == Self.fileWithSites(year: 2026))
            // One year before and one after the locked one, so the order of the years does not matter.
            for year in [2025, 2027] {
                let cleaned = try Data(contentsOf: root.appendingPathComponent("usage-\(year).json"))
                #expect(!String(decoding: cleaned, as: UTF8.self).contains("example"))
            }
        }
    }

    @Test("a file for another year and a file over the size limit stay byte for byte")
    func removeStoredSitesLeavesForeignFiles() throws {
        try Self.withTemporaryDirectory { root in
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("usage-2027.json")
            let otherYear = Self.fileWithSites(year: 2026)
            try otherYear.write(to: file)
            try DirectoryUsageStore(directory: root).removeStoredSites()
            #expect(try Data(contentsOf: file) == otherYear)
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["usage-2027.json"])

            let tooBig = Self.fileWithSites(year: 2027)
            try tooBig.write(to: file)
            try DirectoryUsageStore(directory: root, maximumFileSize: tooBig.count - 1).removeStoredSites()
            #expect(try Data(contentsOf: file) == tooBig)
        }
    }

    @Test("removing the stored domains without a folder does nothing")
    func removeStoredSitesWithoutFolder() throws {
        try Self.withTemporaryDirectory { root in
            try DirectoryUsageStore(directory: root).removeStoredSites()
            #expect(!FileManager.default.fileExists(atPath: root.path))
        }
    }
}
