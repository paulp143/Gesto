/// Turns one year of counters into a `WrappedReport` (issues #216, #220, #221, #222). Pure and deterministic:
/// all ordering ties are resolved in code, so the same usage always gives the same report.
public enum WrappedReportBuilder {
    public static let topGestureLimit = 5
    public static let topAppLimit = 3

    /// `nil` if the period has no counted gesture. `browserBundleIdentifiers` names the apps whose gestures
    /// count as browser gestures.
    public static func build(
        usage: UsageYear,
        period: WrappedPeriod,
        trackingStart: UsageDay?,
        bindings: ActionBindings,
        disabledActions: Set<GestureAction>,
        browserBundleIdentifiers: Set<String>
    ) -> WrappedReport? {
        let inPeriod = usage.counts.filter { period.contains($0.key.day) }
        let gestures = inPeriod.filter { $0.key.action.countsAsGesture }
        let total = saturatingSum(gestures.values)
        guard total > 0 else { return nil }

        let topGestures = Array(rankGestures(gestures).prefix(topGestureLimit))
        let topApps = Array(rankApps(gestures, total: total).prefix(topAppLimit))
        let ring = inPeriod.filter { ringBundle($0.key.action) != nil }
        let ringLaunches = saturatingSum(ring.values)
        let topRingApps = Array(rankRingApps(ring, total: ringLaunches).prefix(topAppLimit))
        let streak = longestStreak(of: gestures)

        let profile = WrappedTitleProfile(
            total: total,
            groupCounts: groupCounts(gestures),
            longGestureCount: sum(gestures) { $0.gesture.directions.count >= 3 },
            singleDirectionCount: sum(gestures) { $0.gesture.directions.count == 1 },
            browserCount: sum(gestures) { key in key.bundleIdentifier.map(browserBundleIdentifiers.contains) ?? false },
            topAppCount: topApps.first?.count ?? 0,
            distinctAppCount: Set(gestures.keys.compactMap(\.bundleIdentifier)).count,
            longestStreak: streak?.length ?? 0,
            weekendCount: sum(gestures) { $0.day.isWeekend }
        )

        return WrappedReport(
            period: period,
            totalGestures: total,
            countedDays: countedDays(inPeriod: inPeriod, period: period, trackingStart: trackingStart),
            topGestures: topGestures,
            topApps: topApps,
            mostActiveDay: mostActiveDay(of: gestures),
            longestStreak: streak,
            months: months(gestures, period: period),
            ringLaunches: ringLaunches,
            topRingApps: topRingApps,
            titleProfile: profile,
            title: WrappedTitle.title(for: profile),
            tips: WrappedTips.tips(
                usedActions: builtInActions(inPeriod),
                bindings: bindings,
                disabledActions: disabledActions
            )
        )
    }

    // MARK: - Counting

    /// Adds counts with saturation at `Int.max`, like `UsageYear.add`.
    private static func saturatingSum<S: Sequence>(_ values: S) -> Int where S.Element == Int {
        values.reduce(0) { partial, value in
            let (sum, overflow) = partial.addingReportingOverflow(value)
            return overflow ? Int.max : sum
        }
    }

    private static func sum(_ entries: [UsageKey: Int], where predicate: (UsageKey) -> Bool) -> Int {
        saturatingSum(entries.filter { predicate($0.key) }.values)
    }

    /// The bundle identifier of a ring launch, `nil` for every other action.
    private static func ringBundle(_ action: UsageAction) -> String? {
        if case .ringLaunch(let bundleIdentifier) = action {
            return bundleIdentifier
        }
        return nil
    }

    private static func builtInActions(_ entries: [UsageKey: Int]) -> Set<GestureAction> {
        var actions: Set<GestureAction> = []
        for key in entries.keys {
            if case .builtIn(let action) = key.action {
                actions.insert(action)
            }
        }
        return actions
    }

    private static func groupCounts(_ gestures: [UsageKey: Int]) -> [ActionGroup: Int] {
        var counts: [ActionGroup: Int] = [:]
        for (key, count) in gestures {
            let group = ActionGroup.group(for: key.action)
            counts[group] = saturatingSum([counts[group, default: 0], count])
        }
        return counts
    }

    /// Per-day totals of counted gestures.
    private static func dayTotals(_ gestures: [UsageKey: Int]) -> [UsageDay: Int] {
        var totals: [UsageDay: Int] = [:]
        for (key, count) in gestures {
            totals[key.day] = saturatingSum([totals[key.day, default: 0], count])
        }
        return totals
    }

    // MARK: - Rankings

    /// Gestures ranked by count, ties by gesture description. Shares are relative to the sum of `entries`.
    private static func rankGestures(_ entries: [UsageKey: Int]) -> [GestureUsage] {
        let total = saturatingSum(entries.values)
        guard total > 0 else { return [] }
        var counts: [Gesture: Int] = [:]
        var actions: [Gesture: [UsageAction: Int]] = [:]
        for (key, count) in entries {
            counts[key.gesture] = saturatingSum([counts[key.gesture, default: 0], count])
            let previous = actions[key.gesture]?[key.action, default: 0] ?? 0
            actions[key.gesture, default: [:]][key.action] = saturatingSum([previous, count])
        }
        var usages: [GestureUsage] = []
        for (gesture, count) in counts {
            // Main action: highest count; on a tie the smaller storage key wins.
            let main = mainAction(actions[gesture] ?? [:])
            usages.append(GestureUsage(
                gesture: gesture, count: count, share: Double(count) / Double(total), mainAction: main
            ))
        }
        return usages.sorted { lhs, rhs in
            lhs.count != rhs.count ? lhs.count > rhs.count : lhs.gesture.description < rhs.gesture.description
        }
    }

    /// The action with the highest count; on a tie the smaller storage key wins.
    private static func mainAction(_ counts: [UsageAction: Int]) -> UsageAction {
        var best: (action: UsageAction, count: Int)?
        for (action, count) in counts {
            guard let current = best else {
                best = (action, count)
                continue
            }
            if count > current.count || (count == current.count && action.storageKey < current.action.storageKey) {
                best = (action, count)
            }
        }
        // Callers pass a non-empty map: every gesture in `entries` has at least one action.
        return best?.action ?? .unrecognized("")
    }

    /// Apps ranked by count, ties by bundle identifier. Keys without an app are ignored.
    private static func rankApps(_ entries: [UsageKey: Int], total: Int) -> [AppUsage] {
        var counts: [String: Int] = [:]
        for (key, count) in entries {
            guard let bundle = key.bundleIdentifier else { continue }
            counts[bundle] = saturatingSum([counts[bundle, default: 0], count])
        }
        return sortedApps(counts, total: total)
    }

    private static func rankRingApps(_ entries: [UsageKey: Int], total: Int) -> [AppUsage] {
        var counts: [String: Int] = [:]
        for (key, count) in entries {
            guard let bundle = ringBundle(key.action) else { continue }
            counts[bundle] = saturatingSum([counts[bundle, default: 0], count])
        }
        return sortedApps(counts, total: total)
    }

    private static func sortedApps(_ counts: [String: Int], total: Int) -> [AppUsage] {
        counts
            .map { AppUsage(bundleIdentifier: $0.key, count: $0.value, share: Double($0.value) / Double(total)) }
            .sorted { lhs, rhs in
                lhs.count != rhs.count ? lhs.count > rhs.count : lhs.bundleIdentifier < rhs.bundleIdentifier
            }
    }

    /// The day with the most counted gestures; on a tie the earlier day.
    private static func mostActiveDay(of gestures: [UsageKey: Int]) -> DayUsage? {
        var best: DayUsage?
        for (day, count) in dayTotals(gestures) {
            guard let current = best else {
                best = DayUsage(day: day, count: count)
                continue
            }
            if count > current.count || (count == current.count && day < current.day) {
                best = DayUsage(day: day, count: count)
            }
        }
        return best
    }

    /// The longest run of consecutive days with counted gestures; on a tie the earlier run.
    private static func longestStreak(of gestures: [UsageKey: Int]) -> Streak? {
        var best: Streak?
        var runStart: UsageDay?
        var runLength = 0
        var previous: UsageDay?
        for day in dayTotals(gestures).keys.sorted() {
            if let previous, day.dayNumber == previous.dayNumber + 1 {
                runLength += 1
            } else {
                runStart = day
                runLength = 1
            }
            previous = day
            if runLength > (best?.length ?? 0), let runStart {
                best = Streak(first: runStart, last: day, length: runLength)
            }
        }
        return best
    }

    // MARK: - Months

    /// One entry per month of the period. The change is against the previous month and `nil` for the first
    /// month or when the previous month is empty.
    private static func months(_ gestures: [UsageKey: Int], period: WrappedPeriod) -> [MonthUsage] {
        let monthNumbers = Array(period.firstDay.month...period.lastDay.month)
        let totals = monthNumbers.map { month in
            saturatingSum(gestures.filter { $0.key.day.month == month }.values)
        }
        return monthNumbers.indices.map { index in
            let month = monthNumbers[index]
            let total = totals[index]
            let previous = index > 0 ? totals[index - 1] : 0
            let change: Double? = index == 0 || previous == 0 ? nil : Double(total - previous) / Double(previous)
            let monthly = gestures.filter { $0.key.day.month == month }
            return MonthUsage(
                month: month,
                total: total,
                topGesture: rankGestures(monthly).first,
                changeFromPrevious: change
            )
        }
    }

    // MARK: - Days

    /// Days from the tracking start (or the first day with data) to the end of the period, at least 1.
    private static func countedDays(inPeriod: [UsageKey: Int], period: WrappedPeriod, trackingStart: UsageDay?) -> Int {
        let firstData = inPeriod.keys.map(\.day).min()
        let base = trackingStart ?? firstData ?? period.firstDay
        let start = max(base, period.firstDay)
        return max(1, period.lastDay.dayNumber - start.dayNumber + 1)
    }
}
