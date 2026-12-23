import Testing
import GestoCore

@Suite("WrappedTitle")
struct WrappedTitleTests {
    /// A profile without any dominant trait, so only the group rules can apply.
    private static func profile(
        total: Int = 100,
        groups: [ActionGroup: Int] = [:],
        longGestures: Int = 0,
        singleDirection: Int = 0,
        browser: Int = 0,
        topApp: Int = 0,
        distinctApps: Int = 1,
        streak: Int = 0,
        weekend: Int = 0
    ) -> WrappedTitleProfile {
        WrappedTitleProfile(
            total: total, groupCounts: groups, longGestureCount: longGestures,
            singleDirectionCount: singleDirection, browserCount: browser, topAppCount: topApp,
            distinctAppCount: distinctApps, longestStreak: streak, weekendCount: weekend
        )
    }

    @Test("a group at exactly the threshold gives its title")
    func thresholdExact() {
        let title = WrappedTitle.title(for: Self.profile(groups: [.navigation: 35, .tabs: 20, .other: 45]))
        #expect(title == .navigator)
    }

    @Test("just below the threshold falls through to the all-rounder")
    func belowThreshold() {
        let title = WrappedTitle.title(for: Self.profile(total: 10_000, groups: [.navigation: 3499, .tabs: 1000]))
        #expect(title == .allRounder)
    }

    @Test("a tie for the top group gives no group title")
    func tie() {
        let title = WrappedTitle.title(for: Self.profile(groups: [.navigation: 40, .timeTravel: 40, .other: 20]))
        #expect(title == .allRounder)
    }

    @Test("a profile without gestures gives the all-rounder")
    func zeroTotal() {
        #expect(WrappedTitle.title(for: Self.profile(total: 0, streak: 40)) == .allRounder)
    }

    @Test("the other group never gives a title, even when dominant")
    func otherDominant() {
        let title = WrappedTitle.title(for: Self.profile(groups: [.other: 60, .navigation: 30]))
        #expect(title == .allRounder)
    }

    @Test("each non-other group maps to its title")
    func mapping() {
        let expected: [(ActionGroup, WrappedTitle)] = [
            (.navigation, .navigator), (.tabs, .tabTamer), (.closing, .closer),
            (.timeTravel, .timeTraveler), (.launcher, .launcher), (.shortcuts, .shortcutSmith),
        ]
        for (group, title) in expected {
            #expect(WrappedTitle.title(for: Self.profile(groups: [group: 50, .other: 50])) == title, "\(group)")
        }
    }

    @Test("a streak of 30 days gives Streak Keeper, and beats a group title")
    func streakKeeper() {
        let title = WrappedTitle.title(for: Self.profile(groups: [.navigation: 90], streak: 30))
        #expect(title == .streakKeeper)
        #expect(WrappedTitle.title(for: Self.profile(groups: [.navigation: 90], streak: 29)) == .navigator)
    }

    @Test("more than 60 % in one app gives Loyalist, exactly 60 % does not")
    func loyalist() {
        #expect(WrappedTitle.title(for: Self.profile(topApp: 61)) == .loyalist)
        #expect(WrappedTitle.title(for: Self.profile(topApp: 60)) == .allRounder)
    }

    @Test("Long-Reach, One-Stroke, Browser Native and Weekender need their share")
    func shareTraits() {
        #expect(WrappedTitle.title(for: Self.profile(longGestures: 50)) == .longReach)
        #expect(WrappedTitle.title(for: Self.profile(singleDirection: 50)) == .oneStroke)
        #expect(WrappedTitle.title(for: Self.profile(browser: 50)) == .browserNative)
        #expect(WrappedTitle.title(for: Self.profile(weekend: 40)) == .weekender)
        #expect(WrappedTitle.title(for: Self.profile(longGestures: 49, singleDirection: 49, browser: 49, weekend: 39)) == .allRounder)
    }

    @Test("ten different apps give App Hopper")
    func appHopper() {
        #expect(WrappedTitle.title(for: Self.profile(distinctApps: 10)) == .appHopper)
        #expect(WrappedTitle.title(for: Self.profile(distinctApps: 9)) == .allRounder)
    }

    @Test("the rules are checked in order: a group title beats a share trait")
    func orderGroupBeforeShares() {
        let title = WrappedTitle.title(for: Self.profile(groups: [.tabs: 50, .other: 50], longGestures: 80))
        #expect(title == .tabTamer)
    }

    @Test("fourteen titles, each reachable")
    func allTitlesCovered() {
        #expect(WrappedTitle.allCases.count == 14)
    }
}
