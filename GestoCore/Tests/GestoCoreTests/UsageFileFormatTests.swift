import Foundation
import Testing
import GestoCore

@Suite("UsageFileFormat")
struct UsageFileFormatTests {
    private static func fixture(_ name: String) throws -> Data {
        let directory = try #require(Bundle.module.url(forResource: "UsageFixtures", withExtension: nil))
        return try Data(contentsOf: directory.appendingPathComponent("\(name).json"))
    }

    private static func key(_ month: Int, _ day: Int, gesture: Gesture, action: UsageAction, app: String?) -> UsageKey {
        UsageKey(day: UsageDay(year: 2027, month: month, day: day)!, gesture: gesture, action: action, bundleIdentifier: app)
    }

    @Test("file names carry the year and parse back")
    func fileNames() {
        #expect(UsageFileFormat.fileName(year: 2027) == "usage-2027.json")
        #expect(UsageFileFormat.year(fromFileName: "usage-2027.json") == 2027)
        #expect(UsageFileFormat.year(fromFileName: "usage-abc.json") == nil)
        #expect(UsageFileFormat.year(fromFileName: "usage-+2027.json") == nil)
        #expect(UsageFileFormat.year(fromFileName: "x.json") == nil)
    }

    @Test("file names outside the storable years or with another spelling are not year files")
    func foreignFileNamesAreNotYearFiles() {
        for name in ["usage--5.json", "usage-1969.json", "usage-10000.json", "usage-02027.json", "usage-.json",
                     "usage-2027.json.corrupt", "usage-2027.JSON"] {
            #expect(UsageFileFormat.year(fromFileName: name) == nil, "\(name)")
        }
        #expect(UsageFileFormat.year(fromFileName: "usage-1970.json") == 1970)
        #expect(UsageFileFormat.year(fromFileName: "usage-9999.json") == 9999)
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
        let known = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        let unknown = Self.key(2, 1, gesture: Gesture.empty, action: .unrecognized("future:thing"), app: nil)
        let original = UsageYear(year: 2027, counts: [known: 17, unknown: 3])
        let data = try UsageFileFormat.encode(original)
        let decoded = try UsageFileFormat.decode(data, expectedYear: 2027)
        #expect(decoded == original)
    }

    @Test("the valid fixture decodes to its counts")
    func validFixture() throws {
        let year = try UsageFileFormat.decode(try Self.fixture("usage-2027-valid"), expectedYear: 2027)
        // Row indices: the first row names the site table entry 0, an old domain that is dropped; gesture index 2
        // is the empty gesture.
        let back = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        let userShortcut = Self.key(1, 5, gesture: Gesture.empty, action: .userShortcut(id: "6F1C2A90-0000-4000-8000-000000000001"), app: "com.apple.Safari")
        #expect(year.counts == [back: 17, userShortcut: 1])
    }

    @Test("rows that differ only by an old domain become one counter with the sum")
    func oldDomainsAreAddedUp() throws {
        let text = #"{"format":1,"year":2027,"gestures":["l"],"actions":["builtIn:back"],"apps":["com.apple.Safari"],"sites":["a.example","b.example"],"days":{"01-05":[[0,0,0,0,3],[0,0,0,1,4],[0,0,0,-1,1]]}}"#
        let year = try UsageFileFormat.decode(Data(text.utf8), expectedYear: 2027)
        let key = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        #expect(year.counts == [key: 8])

        let rewritten = String(decoding: try UsageFileFormat.encode(year), as: UTF8.self)
        #expect(!rewritten.contains("example"))
        #expect(rewritten.contains(#""sites":[]"#))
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
                                   bundleIdentifier: "com.example.app\(index)")
                counts[key] = 17
            }
            day = day.adding(days: 1)
        }
        let data = try UsageFileFormat.encode(UsageYear(year: 2027, counts: counts))
        #expect(data.count < 150_000)
    }
    @Test("the encoded bytes are exactly the documented format v1")
    func encodeProducesTheExactDocumentedBytes() throws {
        let key = Self.key(1, 5, gesture: Gesture(.left), action: .builtIn(.back), app: "com.apple.Safari")
        let data = try UsageFileFormat.encode(UsageYear(year: 2027, counts: [key: 17]))
        let expected = #"{"actions":["builtIn:back"],"apps":["com.apple.Safari"],"days":{"01-05":[[0,0,0,-1,17]]},"format":1,"gestures":["l"],"sites":[],"year":2027}"#
        #expect(String(decoding: data, as: UTF8.self) == expected)
    }

    @Test("a canonical file survives decode and encode byte for byte, with ring launch and shortcut rows")
    func canonicalFixtureIsStable() throws {
        let fixture = try Self.fixture("usage-2027-canonical")
        let year = try UsageFileFormat.decode(fixture, expectedYear: 2027)
        #expect(year.counts.values.reduce(0, +) == 24)
        #expect(try UsageFileFormat.encode(year) == fixture)
    }

    @Test("many keys encode the same bytes whatever the insertion order")
    func encodeIsDeterministicForManyKeys() throws {
        var entries: [(UsageKey, Int)] = []
        for day in 1...28 {
            for (index, direction) in [Direction.up, .down, .left, .right].enumerated() {
                let key = UsageKey(
                    day: UsageDay(year: 2027, month: 1 + day % 12, day: day)!,
                    gesture: Gesture(direction),
                    action: .builtIn(index.isMultiple(of: 2) ? .back : .forward),
                    bundleIdentifier: "com.example.app\(index)"
                )
                entries.append((key, day + index))
            }
        }
        let forward = Dictionary(entries, uniquingKeysWith: +)
        let backward = Dictionary(entries.reversed(), uniquingKeysWith: +)
        #expect(try UsageFileFormat.encode(UsageYear(year: 2027, counts: forward))
            == UsageFileFormat.encode(UsageYear(year: 2027, counts: backward)))
    }

    @Test("a missing top-level field, empty data and truncated data are malformed")
    func malformedDocuments() {
        for text in [#"{"format":1,"year":2027}"#, "", #"{"format":1,"year":2027,"gest"#] {
            #expect(throws: UsageFileError.malformed) {
                try UsageFileFormat.decode(Data(text.utf8), expectedYear: 2027)
            }
        }
    }

    @Test("rows for one key are summed, saturating at Int.max")
    func duplicateRowsAreSummed() throws {
        let rows = #"[[0,0,-1,-1,2],[0,0,-1,-1,3]]"#
        let text = #"{"format":1,"year":2027,"gestures":["l"],"actions":["builtIn:back"],"apps":[],"sites":[],"days":{"01-05":\#(rows)}}"#
        let year = try UsageFileFormat.decode(Data(text.utf8), expectedYear: 2027)
        #expect(year.counts.values.reduce(0, +) == 5)

        let big = #"[[0,0,-1,-1,\#(Int.max)],[0,0,-1,-1,1]]"#
        let saturated = #"{"format":1,"year":2027,"gestures":["l"],"actions":["builtIn:back"],"apps":[],"sites":[],"days":{"01-05":\#(big)}}"#
        let result = try UsageFileFormat.decode(Data(saturated.utf8), expectedYear: 2027)
        #expect(result.counts.values.first == Int.max)
    }

    @Test("a count of Int.max and a leap day round-trip through the file")
    func extremeValuesRoundTrip() throws {
        let leap = UsageKey(day: UsageDay(year: 2028, month: 2, day: 29)!, gesture: Gesture(.right),
                            action: .builtIn(.forward), bundleIdentifier: nil)
        let original = UsageYear(year: 2028, counts: [leap: Int.max])
        let decoded = try UsageFileFormat.decode(try UsageFileFormat.encode(original), expectedYear: 2028)
        #expect(decoded == original)
    }

    @Test("negative or out-of-range indices and malformed day keys are skipped, valid rows stay")
    func badIndicesAndDayKeysAreSkipped() throws {
        let badRows = #"[[-1,0,-1,-1,1],[0,-1,-1,-1,1],[0,0,-2,-1,1],[0,0,-1,5,1]]"#
        let goodRow = #"[[0,0,-1,-1,7]]"#
        let text = #"{"format":1,"year":2027,"gestures":["l"],"actions":["builtIn:back"],"apps":[],"sites":[],"days":{"01-05":\#(badRows),"1-5":\#(goodRow),"01-05-07":\#(goodRow),"ab-cd":\#(goodRow),"01-06":\#(goodRow)}}"#
        let year = try UsageFileFormat.decode(Data(text.utf8), expectedYear: 2027)
        let kept = Self.key(1, 6, gesture: Gesture(.left), action: .builtIn(.back), app: nil)
        #expect(year.counts == [kept: 7])
    }
}
