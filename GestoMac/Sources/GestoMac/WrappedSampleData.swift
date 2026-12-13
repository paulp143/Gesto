#if DEBUG
import GestoCore

/// A fixed report for the Debug preview ("Wrapped Preview (Sample)" in the status menu). It fills every card,
/// so the design can be checked without a year of real usage.
enum WrappedSampleData {
    static func report() -> WrappedReport {
        func day(_ month: Int, _ day: Int) -> UsageDay {
            UsageDay(year: 2027, month: month, day: day)!
        }
        let months = (1...11).map { month in
            MonthUsage(
                month: month,
                total: 900 + month * 10,
                topGesture: GestureUsage(gesture: Gesture(.left), count: 300, share: 0.3, mainAction: .builtIn(.back)),
                changeFromPrevious: month == 1 ? nil : 0.04
            )
        }
        return WrappedReport(
            period: WrappedPeriod(year: 2027)!,
            totalGestures: 12480,
            countedDays: 330,
            topGestures: [
                GestureUsage(gesture: Gesture(.left), count: 880, share: 0.07, mainAction: .builtIn(.back)),
                GestureUsage(gesture: Gesture(.up, .down), count: 620, share: 0.05, mainAction: .builtIn(.find)),
                GestureUsage(gesture: Gesture(.right), count: 500, share: 0.04, mainAction: .userShortcut(id: "sample")),
                GestureUsage(gesture: Gesture(.down), count: 300, share: 0.02, mainAction: .builtIn(.searchMenu)),
                GestureUsage(gesture: Gesture(.right, .left), count: 100, share: 0.01, mainAction: .builtIn(.closeTab)),
            ],
            topApps: [
                AppUsage(bundleIdentifier: "com.apple.Safari", count: 3900, share: 0.31),
                AppUsage(bundleIdentifier: "com.apple.finder", count: 2200, share: 0.18),
                AppUsage(bundleIdentifier: "com.apple.dt.Xcode", count: 1500, share: 0.12),
            ],
            mostActiveDay: DayUsage(day: day(3, 14), count: 212),
            longestStreak: Streak(first: day(3, 1), last: day(3, 23), length: 23),
            months: months,
            ringLaunches: 40,
            topRingApps: [AppUsage(bundleIdentifier: "com.apple.Safari", count: 40, share: 1.0)],
            titleProfile: WrappedTitleProfile(total: 12480),
            title: .streakKeeper,
            tips: [
                WrappedTip(action: .searchMenu, gesture: Gesture(.down, .right)),
                WrappedTip(action: .closeTab, gesture: Gesture(.left, .right)),
                WrappedTip(action: .spotlight, gesture: Gesture(.down, .left)),
            ]
        )
    }
}
#endif
