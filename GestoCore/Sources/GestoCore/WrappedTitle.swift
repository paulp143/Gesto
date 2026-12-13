/// The measures a title is chosen from, computed from one yearly period (issue #221). Shares use `total`,
/// the number of counted gestures in the period (ring launches excluded).
public struct WrappedTitleProfile: Equatable, Sendable {
    public var total: Int
    /// Counted gestures per action group, including `.other`.
    public var groupCounts: [ActionGroup: Int]
    /// Gestures with three or more directions.
    public var longGestureCount: Int
    /// Gestures with exactly one direction.
    public var singleDirectionCount: Int
    /// Gestures that happened on a website (browser host recorded).
    public var siteCount: Int
    /// Gestures in the most used app.
    public var topAppCount: Int
    /// Number of different apps with at least one counted gesture.
    public var distinctAppCount: Int
    /// Longest run of consecutive days with gestures.
    public var longestStreak: Int
    /// Gestures on Saturdays and Sundays.
    public var weekendCount: Int

    public init(
        total: Int,
        groupCounts: [ActionGroup: Int] = [:],
        longGestureCount: Int = 0,
        singleDirectionCount: Int = 0,
        siteCount: Int = 0,
        topAppCount: Int = 0,
        distinctAppCount: Int = 0,
        longestStreak: Int = 0,
        weekendCount: Int = 0
    ) {
        self.total = total
        self.groupCounts = groupCounts
        self.longGestureCount = longGestureCount
        self.singleDirectionCount = singleDirectionCount
        self.siteCount = siteCount
        self.topAppCount = topAppCount
        self.distinctAppCount = distinctAppCount
        self.longestStreak = longestStreak
        self.weekendCount = weekendCount
    }
}

/// The title of a yearly Wrapped (issue #221). Fourteen titles; each has its own icon and accent in the design.
public enum WrappedTitle: String, CaseIterable, Sendable {
    case navigator
    case tabTamer
    case closer
    case timeTraveler
    case launcher
    case shortcutSmith
    case longReach
    case oneStroke
    case browserNative
    case appHopper
    case loyalist
    case streakKeeper
    case weekender
    case allRounder

    /// A group must reach this share of all counted gestures to give its title.
    public static let dominanceThreshold = 0.35
    /// Days in a row with gestures for "Streak Keeper".
    public static let streakKeeperDays = 30
    /// Share of the most used app for "Loyalist".
    public static let loyalistShare = 0.60
    /// Share of gestures with three or more directions for "Long-Reach".
    public static let longReachShare = 0.50
    /// Share of single-direction gestures for "One-Stroke".
    public static let oneStrokeShare = 0.50
    /// Share of gestures on websites for "Browser Native".
    public static let browserNativeShare = 0.50
    /// Number of different apps for "App Hopper".
    public static let appHopperApps = 10
    /// Share of weekend gestures for "Weekender". Two of seven days make up about 29 % by calendar.
    public static let weekenderShare = 0.40

    /// Checks the rules in a fixed order and returns the first match. A profile with no gestures gives
    /// `.allRounder`.
    ///
    /// Order: Streak Keeper, Loyalist, the six group titles, Long-Reach, One-Stroke, Browser Native,
    /// App Hopper, Weekender, then All-Rounder.
    public static func title(for profile: WrappedTitleProfile) -> WrappedTitle {
        guard profile.total > 0 else { return .allRounder }
        let total = Double(profile.total)
        if profile.longestStreak >= streakKeeperDays {
            return .streakKeeper
        }
        if Double(profile.topAppCount) / total > loyalistShare {
            return .loyalist
        }
        if let group = dominantGroup(in: profile) {
            return groupTitle(group)
        }
        if Double(profile.longGestureCount) / total >= longReachShare {
            return .longReach
        }
        if Double(profile.singleDirectionCount) / total >= oneStrokeShare {
            return .oneStroke
        }
        if Double(profile.siteCount) / total >= browserNativeShare {
            return .browserNative
        }
        if profile.distinctAppCount >= appHopperApps {
            return .appHopper
        }
        if Double(profile.weekendCount) / total >= weekenderShare {
            return .weekender
        }
        return .allRounder
    }

    /// The top group other than `.other`, if it reaches `dominanceThreshold` and is unique.
    private static func dominantGroup(in profile: WrappedTitleProfile) -> ActionGroup? {
        let ranked = profile.groupCounts
            .filter { $0.key != .other }
            .sorted { $0.value > $1.value }
        guard let top = ranked.first else { return nil }
        if ranked.count > 1, ranked[1].value == top.value {
            return nil
        }
        guard Double(top.value) / Double(profile.total) >= dominanceThreshold else { return nil }
        return top.key
    }

    private static func groupTitle(_ group: ActionGroup) -> WrappedTitle {
        switch group {
        case .navigation: .navigator
        case .tabs: .tabTamer
        case .closing: .closer
        case .timeTravel: .timeTraveler
        case .launcher: .launcher
        case .shortcuts: .shortcutSmith
        case .other: .allRounder
        }
    }
}
