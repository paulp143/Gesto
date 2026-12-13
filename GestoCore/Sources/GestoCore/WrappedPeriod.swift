/// The fixed period of a yearly Wrapped (issue #216): 1 January to 30 November in local time.
/// December data is stored but belongs to no Wrapped (issue #216, planned decision 2026-12-07).
public struct WrappedPeriod: Equatable, Sendable {
    public let year: Int
    public let firstDay: UsageDay
    public let lastDay: UsageDay

    /// `nil` if the year is outside 1970...9999, the range `UsageDay` can represent.
    public init?(year: Int) {
        guard let firstDay = UsageDay(year: year, month: 1, day: 1),
              let lastDay = UsageDay(year: year, month: 11, day: 30) else { return nil }
        self.year = year
        self.firstDay = firstDay
        self.lastDay = lastDay
    }

    /// Debug "data so far": the period ends on `lastDay` instead of 30 November. `nil` unless `lastDay`
    /// lies in `year`.
    public init?(year: Int, lastDay: UsageDay) {
        guard lastDay.year == year, let firstDay = UsageDay(year: year, month: 1, day: 1) else { return nil }
        self.year = year
        self.firstDay = firstDay
        self.lastDay = lastDay
    }

    public func contains(_ day: UsageDay) -> Bool {
        day >= firstDay && day <= lastDay
    }

    public var dayCount: Int {
        lastDay.dayNumber - firstDay.dayNumber + 1
    }

    /// The year whose Wrapped is shown on `today`: December shows the current year, all other months the
    /// previous one.
    public static func availableYear(on today: UsageDay) -> Int {
        today.month == 12 ? today.year : today.year - 1
    }

    /// The year the notification logic works on: from 1 November on, the current year; before, the previous one.
    public static func notificationYear(on today: UsageDay) -> Int {
        today.month >= 11 ? today.year : today.year - 1
    }
}
