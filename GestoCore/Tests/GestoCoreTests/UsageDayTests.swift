import Foundation
import Testing
import GestoCore

@Suite("UsageDay")
struct UsageDayTests {
    private static func gregorian(timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        return calendar
    }

    private static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    @Test("leap years follow the Gregorian rule")
    func leapYears() {
        #expect(UsageDay.isLeapYear(2000))
        #expect(UsageDay.isLeapYear(2028))
        #expect(!UsageDay.isLeapYear(2100))
        #expect(!UsageDay.isLeapYear(2027))
    }

    @Test("days in month respects leap years")
    func daysInMonth() {
        #expect(UsageDay.daysInMonth(year: 2028, month: 2) == 29)
        #expect(UsageDay.daysInMonth(year: 2027, month: 2) == 28)
        #expect(UsageDay.daysInMonth(year: 2027, month: 4) == 30)
        #expect(UsageDay.daysInMonth(year: 2027, month: 13) == 0)
    }

    @Test("invalid components are rejected")
    func validation() {
        #expect(UsageDay(year: 2027, month: 2, day: 29) == nil)
        #expect(UsageDay(year: 2028, month: 2, day: 29) != nil)
        #expect(UsageDay(year: 2027, month: 13, day: 1) == nil)
        #expect(UsageDay(year: 2027, month: 4, day: 31) == nil)
        #expect(UsageDay(year: 2027, month: 1, day: 0) == nil)
        #expect(UsageDay(year: 1969, month: 12, day: 31) == nil)
    }

    @Test("day numbers count from 1970-01-01")
    func dayNumbers() {
        #expect(UsageDay(year: 1970, month: 1, day: 1)!.dayNumber == 0)
        let newYear = UsageDay(year: 2027, month: 1, day: 1)!
        #expect(UsageDay(year: 2026, month: 12, day: 31)!.adding(days: 1) == newYear)
        #expect(UsageDay(year: 2028, month: 2, day: 28)!.adding(days: 1) == UsageDay(year: 2028, month: 2, day: 29))
        #expect(UsageDay(year: 2028, month: 2, day: 28)!.adding(days: 2) == UsageDay(year: 2028, month: 3, day: 1))
    }

    @Test("dayNumber round-trips for all days of 2027 and 2028")
    func roundTrip() {
        var day = UsageDay(year: 2027, month: 1, day: 1)!
        for _ in 0..<731 {
            #expect(UsageDay(dayNumber: day.dayNumber) == day)
            day = day.adding(days: 1)
        }
    }

    @Test("Berlin day changes at local midnight, both DST switches")
    func berlinDST() {
        let berlin = Self.gregorian(timeZone: "Europe/Berlin")
        #expect(UsageDay(date: Self.date("2027-03-28T01:30:00Z"), calendar: berlin) == UsageDay(year: 2027, month: 3, day: 28))
        #expect(UsageDay(date: Self.date("2027-10-31T00:30:00Z"), calendar: berlin) == UsageDay(year: 2027, month: 10, day: 31))
    }

    @Test("23:30 UTC on Nov 30 is already Dec 1 in Berlin")
    func berlinMidnight() {
        let berlin = Self.gregorian(timeZone: "Europe/Berlin")
        #expect(UsageDay(date: Self.date("2027-11-30T23:30:00Z"), calendar: berlin) == UsageDay(year: 2027, month: 12, day: 1))
    }

    @Test("New Year's Eve in Los Angeles is still Dec 31 when it is Jan 1 in UTC")
    func losAngelesNewYearsEve() {
        let losAngeles = Self.gregorian(timeZone: "America/Los_Angeles")
        #expect(UsageDay(date: Self.date("2028-01-01T07:30:00Z"), calendar: losAngeles) == UsageDay(year: 2027, month: 12, day: 31))
    }

    @Test("ordering and description")
    func orderingAndDescription() {
        let early = UsageDay(year: 2027, month: 1, day: 5)!
        let late = UsageDay(year: 2027, month: 2, day: 1)!
        #expect(early < late)
        #expect(UsageDay(year: 2026, month: 12, day: 31)! < early)
        #expect(early.description == "2027-01-05")
    }
}
