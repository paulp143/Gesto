import Foundation

/// A local calendar day for usage statistics (issue #215). Time zones and DST matter only in
/// `init(date:calendar:)`; everything else is pure Gregorian arithmetic on the day number.
public struct UsageDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// `nil` unless the year is in 1970...9999, the month in 1...12 and the day within the month.
    public init?(year: Int, month: Int, day: Int) {
        guard (1970...9999).contains(year),
              (1...12).contains(month),
              (1...Self.daysInMonth(year: year, month: month)).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The first day that can be stored, 1970-01-01.
    public static let epoch = UsageDay(validYear: 1970, month: 1, day: 1)

    /// Takes the calendar day of `date` in the calendar's time zone. The caller passes a Gregorian calendar.
    /// A date before 1970 (a clock set wrongly, or time zone arithmetic around the epoch) becomes `epoch`,
    /// because a file of an earlier year could be written but never read back. The same fallback applies
    /// if the calendar cannot give year, month and day.
    public init(date: Date, calendar: Calendar) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, year >= 1970, let month = components.month, let day = components.day else {
            self = .epoch
            return
        }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Internal initializer for values that are already valid (from `dayNumber` arithmetic).
    private init(validYear year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Days since 1970-01-01 (Howard Hinnant's `days_from_civil`).
    public var dayNumber: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let shiftedMonth = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * shiftedMonth + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// True on Saturday and Sunday. `dayNumber` 0 is Thursday 1970-01-01 (index 3 with Monday = 0).
    public var isWeekend: Bool { (dayNumber + 3) % 7 >= 5 }

    /// Inverse of `dayNumber` (Hinnant's `civil_from_days`). Precondition: the result is a year in 1970...9999.
    public init(dayNumber: Int) {
        let z = dayNumber + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        self.init(validYear: year, month: month, day: day)
    }

    public func adding(days: Int) -> UsageDay {
        UsageDay(dayNumber: dayNumber + days)
    }

    public static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// Number of days in the month, `0` for an invalid month.
    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2: return isLeapYear(year) ? 29 : 28
        default: return 0
        }
    }

    public static func < (lhs: UsageDay, rhs: UsageDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// ISO format "2027-01-05" (zero-padded, no locale).
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}
