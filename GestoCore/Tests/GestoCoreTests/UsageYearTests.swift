import Testing
import GestoCore

@Suite("UsageYear")
struct UsageYearTests {
    private static func key(
        _ month: Int, _ day: Int, year: Int = 2027,
        gesture: Gesture = Gesture(.left),
        action: UsageAction = .builtIn(.back),
        app: String? = "com.apple.Safari"
    ) -> UsageKey {
        UsageKey(day: UsageDay(year: year, month: month, day: day)!, gesture: gesture, action: action, bundleIdentifier: app, site: nil)
    }

    @Test("a year with only ring launches has no gestures")
    func hasGesturesIgnoresRingLaunches() throws {
        let period = try #require(WrappedPeriod(year: 2027))
        let year = UsageYear(year: 2027, counts: [
            Self.key(3, 1, action: .ringLaunch(bundleIdentifier: "com.apple.Safari")): 4,
        ])
        #expect(!year.hasGestures(in: period))
    }

    @Test("gestures in December do not count for the period")
    func hasGesturesIgnoresDecember() throws {
        let period = try #require(WrappedPeriod(year: 2027))
        let year = UsageYear(year: 2027, counts: [Self.key(12, 3): 2])
        #expect(!year.hasGestures(in: period))
    }

    @Test("a counted gesture inside the period is found")
    func hasGesturesInside() throws {
        let period = try #require(WrappedPeriod(year: 2027))
        let year = UsageYear(year: 2027, counts: [Self.key(11, 30): 1])
        #expect(year.hasGestures(in: period))
    }

    @Test("adding sums counts for the same key")
    func addSums() {
        let key = Self.key(1, 5)
        var year = UsageYear(year: 2027)
        year.add([key: 2])
        year.add([key: 3])
        #expect(year.counts[key] == 5)
    }

    @Test("adding saturates at Int.max instead of overflowing")
    func addSaturates() {
        let key = Self.key(1, 5)
        var year = UsageYear(year: 2027, counts: [key: Int.max - 1])
        year.add([key: 5])
        #expect(year.counts[key] == Int.max)
    }

    @Test("keys of other years are dropped in init and in add")
    func foreignYearDropped() {
        let foreign = Self.key(12, 31, year: 2026)
        var year = UsageYear(year: 2027, counts: [foreign: 4, Self.key(1, 1): 1])
        #expect(year.counts.count == 1)
        year.add([foreign: 9])
        #expect(year.counts[foreign] == nil)
    }

    @Test("non-positive counts are dropped")
    func nonPositiveDropped() {
        let zero = Self.key(1, 2)
        let negative = Self.key(1, 3, action: .builtIn(.forward))
        var year = UsageYear(year: 2027, counts: [zero: 0, negative: -4])
        #expect(year.isEmpty)
        year.add([zero: 0])
        #expect(year.isEmpty)
    }

    @Test("earliest day is the smallest day with counts")
    func earliestDay() {
        let year = UsageYear(year: 2027, counts: [Self.key(3, 1): 1, Self.key(1, 9): 2, Self.key(1, 20): 1])
        #expect(year.earliestDay == UsageDay(year: 2027, month: 1, day: 9))
        #expect(UsageYear(year: 2027).earliestDay == nil)
    }
}
