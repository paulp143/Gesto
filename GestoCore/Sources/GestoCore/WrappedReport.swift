/// One gesture with its count, its share of the counted gestures it was ranked against, and the action
/// performed most often with it.
public struct GestureUsage: Equatable, Sendable {
    public let gesture: Gesture
    public let count: Int
    public let share: Double
    public let mainAction: UsageAction

    public init(gesture: Gesture, count: Int, share: Double, mainAction: UsageAction) {
        self.gesture = gesture
        self.count = count
        self.share = share
        self.mainAction = mainAction
    }
}

/// One app with its count of counted gestures and its share of the total.
public struct AppUsage: Equatable, Sendable {
    public let bundleIdentifier: String
    public let count: Int
    public let share: Double

    public init(bundleIdentifier: String, count: Int, share: Double) {
        self.bundleIdentifier = bundleIdentifier
        self.count = count
        self.share = share
    }
}

/// The day with the most counted gestures.
public struct DayUsage: Equatable, Sendable {
    public let day: UsageDay
    public let count: Int

    public init(day: UsageDay, count: Int) {
        self.day = day
        self.count = count
    }
}

/// A run of consecutive days with counted gestures, inclusive on both ends.
public struct Streak: Equatable, Sendable {
    public let first: UsageDay
    public let last: UsageDay
    public let length: Int

    public init(first: UsageDay, last: UsageDay, length: Int) {
        self.first = first
        self.last = last
        self.length = length
    }
}

/// One month of the Wrapped period.
public struct MonthUsage: Equatable, Sendable {
    public let month: Int
    public let total: Int
    /// The top gesture of this month. Its `share` is relative to this month's total.
    public let topGesture: GestureUsage?
    /// Change against the previous month, `nil` for the first month or when the previous month is empty.
    public let changeFromPrevious: Double?

    public init(month: Int, total: Int, topGesture: GestureUsage?, changeFromPrevious: Double?) {
        self.month = month
        self.total = total
        self.topGesture = topGesture
        self.changeFromPrevious = changeFromPrevious
    }
}

/// Everything the Wrapped shows for one period (issues #216, #220, #221, #222).
public struct WrappedReport: Equatable, Sendable {
    /// The assumed time per gesture; the time saved is a rough estimate, not a measurement.
    public static let secondsSavedPerGesture = 2

    public let period: WrappedPeriod
    public let totalGestures: Int
    /// Days from the tracking start (or the first day with data) to the end of the period, at least 1.
    public let countedDays: Int
    /// At most `WrappedReportBuilder.topGestureLimit` entries.
    public let topGestures: [GestureUsage]
    /// At most `WrappedReportBuilder.topAppLimit` entries.
    public let topApps: [AppUsage]
    public let mostActiveDay: DayUsage?
    public let longestStreak: Streak?
    /// One entry per month of the period, in order.
    public let months: [MonthUsage]
    public let ringLaunches: Int
    /// At most `WrappedReportBuilder.topAppLimit` entries, shares relative to `ringLaunches`.
    public let topRingApps: [AppUsage]
    public let titleProfile: WrappedTitleProfile
    public let title: WrappedTitle
    public let tips: [WrappedTip]

    public init(
        period: WrappedPeriod,
        totalGestures: Int,
        countedDays: Int,
        topGestures: [GestureUsage],
        topApps: [AppUsage],
        mostActiveDay: DayUsage?,
        longestStreak: Streak?,
        months: [MonthUsage],
        ringLaunches: Int,
        topRingApps: [AppUsage],
        titleProfile: WrappedTitleProfile,
        title: WrappedTitle,
        tips: [WrappedTip]
    ) {
        self.period = period
        self.totalGestures = totalGestures
        self.countedDays = countedDays
        self.topGestures = topGestures
        self.topApps = topApps
        self.mostActiveDay = mostActiveDay
        self.longestStreak = longestStreak
        self.months = months
        self.ringLaunches = ringLaunches
        self.topRingApps = topRingApps
        self.titleProfile = titleProfile
        self.title = title
        self.tips = tips
    }

    /// Average counted gestures per counted day.
    public var averagePerDay: Double {
        Double(totalGestures) / Double(countedDays)
    }

    /// Estimated time saved in seconds.
    public var timeSavedSeconds: Int {
        totalGestures * Self.secondsSavedPerGesture
    }
}
