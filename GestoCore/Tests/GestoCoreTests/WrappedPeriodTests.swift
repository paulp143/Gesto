import Testing
import GestoCore

@Suite("WrappedPeriod")
struct WrappedPeriodTests {
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> UsageDay {
        UsageDay(year: year, month: month, day: day)!
    }

    @Test("2027 runs from 1 January to 30 November, 334 days")
    func dayCount2027() throws {
        let period = try #require(WrappedPeriod(year: 2027))
        #expect(period.firstDay == Self.day(2027, 1, 1))
        #expect(period.lastDay == Self.day(2027, 11, 30))
        #expect(period.dayCount == 334)
    }

    @Test("leap year 2028 has 335 days")
    func dayCount2028() throws {
        let period = try #require(WrappedPeriod(year: 2028))
        #expect(period.dayCount == 335)
    }

    @Test("November 30 is in the period, December 1 is not")
    func containsNov30NotDec1() throws {
        let period = try #require(WrappedPeriod(year: 2027))
        #expect(period.contains(Self.day(2027, 11, 30)))
        #expect(!period.contains(Self.day(2027, 12, 1)))
        #expect(period.contains(Self.day(2027, 1, 1)))
        #expect(!period.contains(Self.day(2026, 12, 31)))
    }

    @Test("years outside the representable range give no period")
    func unrepresentableYear() {
        #expect(WrappedPeriod(year: 1969) == nil)
        #expect(WrappedPeriod(year: 10_000) == nil)
    }

    @Test("debug period ends on the given day in the same year only")
    func debugPeriodValidation() throws {
        let partial = try #require(WrappedPeriod(year: 2027, lastDay: Self.day(2027, 6, 10)))
        #expect(partial.dayCount == 161)
        #expect(!partial.contains(Self.day(2027, 6, 11)))
        #expect(WrappedPeriod(year: 2027, lastDay: Self.day(2028, 1, 1)) == nil)
    }

    @Test("availableYear is the previous year until December")
    func availableYear() {
        #expect(WrappedPeriod.availableYear(on: Self.day(2027, 11, 30)) == 2026)
        #expect(WrappedPeriod.availableYear(on: Self.day(2027, 12, 1)) == 2027)
        #expect(WrappedPeriod.availableYear(on: Self.day(2028, 1, 1)) == 2027)
        #expect(WrappedPeriod.availableYear(on: Self.day(2027, 10, 31)) == 2026)
    }

    @Test("notificationYear switches on 1 November")
    func notificationYear() {
        #expect(WrappedPeriod.notificationYear(on: Self.day(2027, 10, 31)) == 2026)
        #expect(WrappedPeriod.notificationYear(on: Self.day(2027, 11, 1)) == 2027)
        #expect(WrappedPeriod.notificationYear(on: Self.day(2028, 1, 5)) == 2027)
    }
}
