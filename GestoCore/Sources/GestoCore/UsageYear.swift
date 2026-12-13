/// One calendar year of usage counters (issue #215). A value type, so the file layer can merge
/// into it without shared state.
public struct UsageYear: Equatable, Sendable {
    public let year: Int
    /// Only keys whose day is in `year`, each with a count above zero.
    public private(set) var counts: [UsageKey: Int]

    /// Drops keys of other years and non-positive counts.
    public init(year: Int, counts: [UsageKey: Int] = [:]) {
        self.year = year
        self.counts = [:]
        add(counts)
    }

    /// Adds `increments` with saturation at `Int.max`. Ignores keys of other years and counts of zero or less.
    public mutating func add(_ increments: [UsageKey: Int]) {
        for (key, count) in increments where key.day.year == year && count > 0 {
            let (sum, overflow) = counts[key, default: 0].addingReportingOverflow(count)
            counts[key] = overflow ? Int.max : sum
        }
    }

    public var isEmpty: Bool { counts.isEmpty }

    /// The first day with a count, `nil` if the year is empty.
    public var earliestDay: UsageDay? { counts.keys.map(\.day).min() }
}

extension UsageYear {
    /// `true` if any counted gesture (not a ring launch) happened inside `period`.
    public func hasGestures(in period: WrappedPeriod) -> Bool {
        counts.keys.contains { key in
            period.contains(key.day) && key.action.countsAsGesture
        }
    }
}
