import Foundation
import GestoCore
import Testing

@Suite("WrappedPresentation")
struct WrappedPresentationTests {
    private static func day(_ month: Int, _ day: Int) -> UsageDay {
        UsageDay(year: 2027, month: month, day: day)!
    }

    @Test("every gesture action has a non-empty English title")
    func gestureActionTitles() {
        for action in GestureAction.allCases {
            #expect(!WrappedPresentation.title(for: action).isEmpty, "\(action)")
        }
        #expect(WrappedPresentation.title(for: GestureAction.searchMenu) == "Search Menu")
        #expect(WrappedPresentation.title(for: GestureAction.appFunctionMenu) == "Function Menu")
        #expect(WrappedPresentation.title(for: GestureAction.closeTab) == "Close Tab")
        #expect(WrappedPresentation.title(for: GestureAction.reopenTab) == "Reopen Tab")
    }

    @Test("every system function has a non-empty English title")
    func systemFunctionTitles() {
        for function in SystemFunction.allCases {
            #expect(!WrappedPresentation.title(for: function).isEmpty, "\(function)")
        }
    }

    @Test("a user shortcut shows its current title, a deleted one becomes Custom shortcut")
    func userShortcutTitles() {
        let titles = ["known-id": "Reload Window"]
        let known = WrappedPresentation.title(
            for: UsageAction.userShortcut(id: "known-id"),
            appName: { $0 },
            userShortcutTitle: { titles[$0] }
        )
        let deleted = WrappedPresentation.title(
            for: UsageAction.userShortcut(id: "gone"),
            appName: { $0 },
            userShortcutTitle: { titles[$0] }
        )
        #expect(known == "Reload Window")
        #expect(deleted == "Custom shortcut")
    }

    @Test("a custom action shows its own title and an app action shows the app name")
    func customAndAppTitles() {
        let custom = WrappedPresentation.title(
            for: UsageAction.custom(title: "Reload"), appName: { $0 }, userShortcutTitle: { _ in nil }
        )
        let app = WrappedPresentation.title(
            for: UsageAction.ringLaunch(bundleIdentifier: "com.apple.Safari"),
            appName: { _ in "Safari" }, userShortcutTitle: { _ in nil }
        )
        #expect(custom == "Reload")
        #expect(app == "Open Safari")
    }

    @Test("all fourteen titles have a name, a description and a symbol")
    func titleTexts() {
        for title in WrappedTitle.allCases {
            #expect(WrappedPresentation.titleName(title).hasPrefix("The "), "\(title)")
            #expect(!WrappedPresentation.titleDescription(title).isEmpty, "\(title)")
            #expect(!WrappedPresentation.titleSymbol(title).isEmpty, "\(title)")
        }
        #expect(WrappedTitle.allCases.count == 14)
    }

    @Test("time formats: seconds, minutes, hours")
    func timeSaved() {
        #expect(WrappedPresentation.timeSaved(seconds: 0) == "0 s")
        #expect(WrappedPresentation.timeSaved(seconds: 59) == "59 s")
        #expect(WrappedPresentation.timeSaved(seconds: 60) == "1 min")
        #expect(WrappedPresentation.timeSaved(seconds: 2700) == "45 min")
        #expect(WrappedPresentation.timeSaved(seconds: 3600) == "1 h 0 min")
        #expect(WrappedPresentation.timeSaved(seconds: 11520) == "3 h 12 min")
        #expect(WrappedPresentation.timeSaved(seconds: 360_000) == "100 h 0 min")
    }

    @Test("counts are grouped with commas, independent of the locale")
    func counts() {
        #expect(WrappedPresentation.count(0) == "0")
        #expect(WrappedPresentation.count(999) == "999")
        #expect(WrappedPresentation.count(1000) == "1,000")
        #expect(WrappedPresentation.count(12480) == "12,480")
        #expect(WrappedPresentation.perDay(34.4) == "Ø 34 per day")
    }

    @Test("percent and day texts")
    func percentAndDays() {
        #expect(WrappedPresentation.percent(0.37) == "37 %")
        #expect(WrappedPresentation.percent(0.0) == "0 %")
        #expect(WrappedPresentation.dayText(Self.day(3, 14)) == "14 March")
        #expect(WrappedPresentation.monthName(1) == "January")
        #expect(WrappedPresentation.monthName(12) == "December")
    }

    @Test("month change: first month, no value, rising and falling")
    func monthChange() {
        let first = MonthUsage(month: 1, total: 980, topGesture: nil, changeFromPrevious: nil)
        let empty = MonthUsage(month: 4, total: 0, topGesture: nil, changeFromPrevious: nil)
        let rising = MonthUsage(month: 2, total: 1140, topGesture: nil, changeFromPrevious: 0.16)
        let falling = MonthUsage(month: 11, total: 1050, topGesture: nil, changeFromPrevious: -0.05)
        #expect(WrappedPresentation.monthChange(first, isFirst: true) == "first month")
        #expect(WrappedPresentation.monthChange(empty, isFirst: false) == "—")
        #expect(WrappedPresentation.monthChange(rising, isFirst: false) == "+16 %")
        #expect(WrappedPresentation.monthChange(falling, isFirst: false) == "\u{2212}5 %")
    }

    @Test("page indicator counts nine cards")
    func pageIndicator() {
        #expect(WrappedPresentation.pageIndicator(.total) == "01 / 09")
        #expect(WrappedPresentation.pageIndicator(.title) == "07 / 09")
        #expect(WrappedPresentation.pageIndicator(.tips) == "08 / 09")
        #expect(WrappedPresentation.pageIndicator(.summary) == "09 / 09")
    }

    @Test("menu, window, notification and file names")
    func fixedNames() {
        #expect(WrappedPresentation.menuTitle(year: 2027) == "Your 2027 Wrapped")
        #expect(WrappedPresentation.windowTitle(year: 2027) == "Gesto Wrapped 2027")
        #expect(WrappedPresentation.notificationTitle == "Your Gesto Wrapped is ready")
        #expect(WrappedPresentation.notificationBody(year: 2027) == "See how you gestured through 2027.")
        #expect(WrappedPresentation.exportFileName(year: 2027) == "Gesto-Wrapped-2027.png")
    }

    @Test("a tip reads as a sentence with the gesture and the action")
    func tipText() {
        let tip = WrappedTip(action: .back, gesture: Gesture(.left))
        #expect(WrappedPresentation.tipText(tip) == "Try \(Gesture(.left).description) for Back.")
    }
}
