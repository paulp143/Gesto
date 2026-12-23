import Foundation
import Testing
import GestoCore

@Suite("WrappedReportBuilder")
struct WrappedReportBuilderTests {
    private static func fixture(_ name: String, year: Int) throws -> UsageYear {
        let directory = try #require(Bundle.module.url(forResource: "UsageFixtures", withExtension: nil))
        let data = try Data(contentsOf: directory.appendingPathComponent("\(name).json"))
        return try UsageFileFormat.decode(data, expectedYear: year)
    }

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> UsageDay {
        UsageDay(year: year, month: month, day: day)!
    }

    private static func build(
        _ usage: UsageYear,
        year: Int = 2027,
        trackingStart: UsageDay? = nil,
        browsers: Set<String> = []
    ) throws -> WrappedReport {
        let period = try #require(WrappedPeriod(year: year))
        return try #require(WrappedReportBuilder.build(
            usage: usage, period: period, trackingStart: trackingStart,
            bindings: ActionBindings(), disabledActions: [], browserBundleIdentifiers: browsers
        ))
    }

    @Test("navigator fixture: total, top gestures with share and main action")
    func navigatorTotals() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        #expect(report.totalGestures == 100)
        #expect(report.topGestures.map(\.count) == [90, 10])
        #expect(report.topGestures.map(\.gesture) == [Gesture(.left), Gesture(.up)])
        #expect(abs(report.topGestures[0].share - 0.9) < 1e-9)
        #expect(report.topGestures[0].mainAction == .builtIn(.back))
        #expect(report.topGestures[1].mainAction == .builtIn(.closeTab))
        #expect(report.title == .navigator)
    }

    @Test("top apps are ordered by count, ties by bundle identifier, ring launches excluded")
    func topApps() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        #expect(report.topApps.map(\.bundleIdentifier) == ["com.apple.Safari", "com.apple.finder"])
        #expect(report.topApps.map(\.count) == [50, 50])
        #expect(abs(report.topApps[1].share - 0.5) < 1e-9)
    }

    @Test("most active day and longest streak")
    func activeDayAndStreak() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        #expect(report.mostActiveDay == DayUsage(day: Self.day(2027, 3, 10), count: 50))
        #expect(report.longestStreak == Streak(first: Self.day(2027, 1, 5), last: Self.day(2027, 1, 5), length: 1))
    }

    @Test("months: one per month, first month and zero months have no change, top gesture per month")
    func months() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        #expect(report.months.count == 11)
        #expect(report.months[0].changeFromPrevious == nil)
        #expect(report.months[1].total == 0)
        #expect(report.months[1].topGesture == nil)
        #expect(report.months[1].changeFromPrevious == -1.0)
        #expect(report.months[2].changeFromPrevious == nil)
        #expect(report.months[2].topGesture?.mainAction == .builtIn(.back))
        #expect(report.months[5].topGesture?.mainAction == .builtIn(.closeTab))
    }

    @Test("ring launches are counted apart and not in the total")
    func ringLaunches() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        #expect(report.ringLaunches == 5)
        #expect(report.totalGestures == 100)
        #expect(report.topRingApps == [AppUsage(bundleIdentifier: "com.apple.Safari", count: 5, share: 1.0)])
    }

    @Test("counted days start at the first day with data without a tracking start")
    func countedDaysWithoutTrackingStart() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        #expect(report.countedDays == 330)
        #expect(abs(report.averagePerDay - 100.0 / 330.0) < 1e-9)
        #expect(report.timeSavedSeconds == 200)
    }

    @Test("a late tracking start shortens the counted days, 10 June to 30 November is 174")
    func countedDaysLateStart() throws {
        let report = try Self.build(
            try Self.fixture("wrapped-2027-late-start", year: 2027),
            trackingStart: Self.day(2027, 6, 10)
        )
        #expect(report.totalGestures == 10)
        #expect(report.countedDays == 174)
    }

    @Test("a tracking start before the period counts the whole period, 334 days")
    func countedDaysEarlyStart() throws {
        let report = try Self.build(
            try Self.fixture("wrapped-2027-navigator", year: 2027),
            trackingStart: Self.day(2026, 12, 1)
        )
        #expect(report.countedDays == 334)
    }

    @Test("all-rounder fixture: no group dominates, no share trait applies")
    func allRounder() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-all-rounder", year: 2027))
        #expect(report.totalGestures == 50)
        #expect(report.titleProfile.weekendCount == 0)
        #expect(report.title == .allRounder)
    }

    @Test("a tie for the top group gives no group title, ties for days and gestures go to the earlier day and smaller description")
    func tie() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-tie", year: 2027))
        #expect(report.title == .allRounder)
        #expect(report.mostActiveDay?.day == Self.day(2027, 1, 4))
        #expect(report.topGestures.map(\.count) == [40, 40])
        #expect(report.topGestures.first?.gesture == Gesture(.left, .right))
    }

    @Test("leap year 2028: streak crosses 29 February, December is ignored, 277 counted days")
    func leapYear() throws {
        let report = try Self.build(try Self.fixture("wrapped-2028-leap", year: 2028), year: 2028)
        #expect(report.totalGestures == 16)
        #expect(report.longestStreak == Streak(first: Self.day(2028, 2, 28), last: Self.day(2028, 3, 1), length: 3))
        #expect(report.countedDays == 277)
    }

    @Test("December data is not part of the Wrapped")
    func december() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-with-december", year: 2027))
        #expect(report.totalGestures == 10)
        #expect(report.mostActiveDay == DayUsage(day: Self.day(2027, 1, 5), count: 10))
        #expect(report.months.count == 11)
    }

    @Test("a streak of 30 days gives the Streak Keeper title")
    func streakKeeper() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-streak-keeper", year: 2027))
        #expect(report.longestStreak?.length == 30)
        #expect(report.title == .streakKeeper)
    }

    @Test("Saturday and Sunday gestures give the Weekender title")
    func weekender() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-weekender", year: 2027))
        #expect(report.titleProfile.weekendCount == 20)
        #expect(report.title == .weekender)
    }

    @Test("the title profile carries the counts the rules use")
    func titleProfile() throws {
        let report = try Self.build(try Self.fixture("wrapped-2027-navigator", year: 2027))
        let profile = report.titleProfile
        #expect(profile.total == 100)
        #expect(profile.groupCounts[.navigation] == 90)
        #expect(profile.groupCounts[.tabs] == 10)
        #expect(profile.singleDirectionCount == 100)
        #expect(profile.longGestureCount == 0)
        #expect(profile.browserCount == 0)
        #expect(profile.topAppCount == 50)
        #expect(profile.distinctAppCount == 2)
        #expect(profile.longestStreak == 1)
        #expect(profile.weekendCount == 0)
    }

    @Test("gestures in a browser app give the browser title")
    func browserTitle() throws {
        let report = try Self.build(
            try Self.fixture("wrapped-2027-all-rounder", year: 2027),
            browsers: ["com.apple.Safari"]
        )
        #expect(report.titleProfile.browserCount == 30)
        #expect(report.title == .browserNative)
    }

    @Test("counts saturate at Int.max instead of trapping")
    func saturatingCounts() throws {
        let day = Self.day(2027, 3, 10)
        let usage = UsageYear(year: 2027, counts: [
            UsageKey(day: day, gesture: Gesture(.left), action: .builtIn(.back), bundleIdentifier: "com.apple.Safari"): Int.max,
            UsageKey(day: day, gesture: Gesture(.left), action: .builtIn(.back), bundleIdentifier: "com.apple.finder"): 1,
        ])
        let report = try Self.build(usage)
        #expect(report.totalGestures == Int.max)
        #expect(report.countedDays >= 1)
        #expect(report.topGestures.first?.share.isFinite == true)
    }

    @Test("no counted gesture in the period gives no report")
    func emptyPeriod() throws {
        let period = try #require(WrappedPeriod(year: 2027))
        let report = WrappedReportBuilder.build(
            usage: UsageYear(year: 2027), period: period, trackingStart: nil,
            bindings: ActionBindings(), disabledActions: [], browserBundleIdentifiers: []
        )
        #expect(report == nil)
    }
}
