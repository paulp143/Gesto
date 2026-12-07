import Foundation
import Testing
import GestoCore

@Suite("UsageFileFormat")
struct UsageFileFormatTests {
    private static func fixture(_ name: String) throws -> Data {
        let directory = try #require(Bundle.module.url(forResource: "UsageFixtures", withExtension: nil))
        return try Data(contentsOf: directory.appendingPathComponent("\(name).json"))
    }

    private static func key(_ month: Int, _ day: Int, gesture: Gesture, action: UsageAction, app: String?, site: String? = nil) -> UsageKey {
        UsageKey(day: UsageDay(year: 2027, month: month, day: day)!, gesture: gesture, action: action, bundleIdentifier: app, site: site)
    }

    @Test("file names carry the year and parse back")
    func fileNames() {
        #expect(UsageFileFormat.fileName(year: 2027) == "usage-2027.json")
        #expect(UsageFileFormat.year(fromFileName: "usage-2027.json") == 2027)
        #expect(UsageFileFormat.year(fromFileName: "usage-abc.json") == nil)
        #expect(UsageFileFormat.year(fromFileName: "usage-+2027.json") == nil)
        #expect(UsageFileFormat.year(fromFileName: "x.json") == nil)
    }

    @Test("encoding is deterministic regardless of insertion order")
    func encodeIsDeterministic() throws {
        let a = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        let b = Self.key(1, 6, gesture: Gesture(.up, .left), action: .custom(title: "Reload"), app: nil)
        let first = try UsageFileFormat.encode(UsageYear(year: 2027, counts: [a: 1, b: 2]))
        let second = try UsageFileFormat.encode(UsageYear(year: 2027, counts: [b: 2, a: 1]))
        #expect(first == second)
    }

    @Test("encode then decode returns the same counts, including unknown actions")
    func roundTrip() throws {
        let known = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari", site: "github.com")
        let unknown = Self.key(2, 1, gesture: Gesture.empty, action: .unrecognized("future:thing"), app: nil)
        let original = UsageYear(year: 2027, counts: [known: 17, unknown: 3])
        let data = try UsageFileFormat.encode(original)
        let decoded = try UsageFileFormat.decode(data, expectedYear: 2027)
        #expect(decoded == original)
    }

    @Test("the valid fixture decodes to its counts")
    func validFixture() throws {
        let year = try UsageFileFormat.decode(try Self.fixture("usage-2027-valid"), expectedYear: 2027)
        // Row indices: site -1 means no site; gesture index 2 is the empty gesture.
        let back = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        let userShortcut = Self.key(1, 5, gesture: Gesture.empty, action: .userShortcut(id: "6F1C2A90-0000-4000-8000-000000000001"), app: "com.apple.Safari")
        #expect(year.counts == [back: 17, userShortcut: 1])
    }

    @Test("lossy rows are dropped while the valid rows are kept")
    func lossyRows() throws {
        let year = try UsageFileFormat.decode(try Self.fixture("usage-2027-lossy-rows"), expectedYear: 2027)
        let fifth = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        let sixth = Self.key(1, 6, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        #expect(year.counts == [fifth: 3, sixth: 5])
    }

    @Test("unknown action keys are kept as unrecognized and survive a rewrite")
    func unknownAction() throws {
        let year = try UsageFileFormat.decode(try Self.fixture("usage-2027-unknown-action"), expectedYear: 2027)
        let actions = Set(year.counts.keys.map(\.action))
        #expect(actions == [
            .unrecognized("builtIn:doesNotExist"),
            .custom(title: "A: B"),
            .unrecognized("foo:bar"),
        ])
        #expect(year.counts.values.reduce(0, +) == 7)
        let rewritten = try UsageFileFormat.decode(try UsageFileFormat.encode(year), expectedYear: 2027)
        #expect(rewritten == year)
    }

    @Test("a newer format version is refused")
    func unsupportedFormat() throws {
        #expect(throws: UsageFileError.unsupportedFormat(2)) {
            try UsageFileFormat.decode(try Self.fixture("usage-format-2"), expectedYear: 2027)
        }
    }

    @Test("a file that is not an object is malformed")
    func notObject() throws {
        #expect(throws: UsageFileError.malformed) {
            try UsageFileFormat.decode(try Self.fixture("usage-not-object"), expectedYear: 2027)
        }
    }

    @Test("a file for another year is refused")
    func yearMismatch() throws {
        #expect(throws: UsageFileError.yearMismatch(expected: 2027, found: 2026)) {
            try UsageFileFormat.decode(try Self.fixture("usage-year-mismatch"), expectedYear: 2027)
        }
    }

    @Test("a synthetic year of 365 days with 20 rows each stays below 150 KB")
    func syntheticYearSize() throws {
        var counts: [UsageKey: Int] = [:]
        var day = UsageDay(year: 2027, month: 1, day: 1)!
        for _ in 0..<365 {
            for index in 0..<20 {
                let key = UsageKey(day: day, gesture: Gesture(.left), action: .builtIn(.back),
                                   bundleIdentifier: "com.example.app\(index)", site: nil)
                counts[key] = 17
            }
            day = day.adding(days: 1)
        }
        let data = try UsageFileFormat.encode(UsageYear(year: 2027, counts: counts))
        #expect(data.count < 150_000)
    }
}
