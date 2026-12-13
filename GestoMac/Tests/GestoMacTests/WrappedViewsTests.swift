import AppKit
import Foundation
import GestoCore
import SwiftUI
import Testing

/// The exporter these view tests hold; they never call it.
@MainActor
private final class IdleExporter: WrappedExporting {
    func export(_ model: WrappedModel) -> Bool {
        false
    }
}

@Suite("WrappedViews")
@MainActor
struct WrappedViewsTests {
    private static func day(_ month: Int, _ day: Int) -> UsageDay {
        UsageDay(year: 2027, month: month, day: day)!
    }

    /// A report with every card filled: streak, eleven months, three tips, apps and ring launches.
    private static func filledModel() -> WrappedModel {
        let months = (1...11).map { month in
            MonthUsage(
                month: month,
                total: 900 + month * 10,
                topGesture: GestureUsage(gesture: Gesture(.left), count: 300, share: 0.3, mainAction: .builtIn(.back)),
                changeFromPrevious: month == 1 ? nil : 0.04
            )
        }
        let report = WrappedReport(
            period: WrappedPeriod(year: 2027)!,
            totalGestures: 12480,
            countedDays: 330,
            topGestures: [
                GestureUsage(gesture: Gesture(.left), count: 880, share: 0.07, mainAction: .builtIn(.back)),
                GestureUsage(gesture: Gesture(.up, .down), count: 620, share: 0.05, mainAction: .builtIn(.find)),
                GestureUsage(gesture: Gesture(.right), count: 500, share: 0.04, mainAction: .userShortcut(id: "id-1")),
                GestureUsage(gesture: Gesture(.down), count: 300, share: 0.02, mainAction: .builtIn(.searchMenu)),
                GestureUsage(gesture: Gesture(.right, .left), count: 100, share: 0.01, mainAction: .activateApp(bundleIdentifier: "com.apple.finder")),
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
        return WrappedModel(
            report: report,
            appName: { ["com.apple.Safari": "Safari", "com.apple.finder": "Finder"][$0] },
            userShortcutTitles: ["id-1": "Reload Window"],
            exporter: IdleExporter()
        )
    }

    /// The same shape with nothing to show: no apps, no tips, no active day, no streak, empty months.
    private static func emptyModel() -> WrappedModel {
        let months = (1...11).map { month in
            MonthUsage(month: month, total: 0, topGesture: nil, changeFromPrevious: nil)
        }
        let report = WrappedReport(
            period: WrappedPeriod(year: 2027)!,
            totalGestures: 1,
            countedDays: 1,
            topGestures: [GestureUsage(gesture: Gesture(.left), count: 1, share: 1.0, mainAction: .builtIn(.back))],
            topApps: [],
            mostActiveDay: nil,
            longestStreak: nil,
            months: months,
            ringLaunches: 0,
            topRingApps: [],
            titleProfile: WrappedTitleProfile(total: 1),
            title: .allRounder,
            tips: []
        )
        return WrappedModel(report: report, appName: { _ in nil }, userShortcutTitles: [:], exporter: IdleExporter())
    }

    private static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let rep = NSBitmapImageRep(data: data) else { return nil }
        return (rep.pixelsWide, rep.pixelsHigh)
    }

    @Test("the window lays out on every card, with filled and with empty data")
    func windowLaysOutOnEveryCard() {
        for model in [Self.filledModel(), Self.emptyModel()] {
            while true {
                let hosting = NSHostingView(rootView: WrappedView(model: model))
                hosting.frame = NSRect(x: 0, y: 0, width: 420, height: 760)
                hosting.layoutSubtreeIfNeeded()
                #expect(hosting.fittingSize.width > 0, "\(model.card)")
                #expect(hosting.fittingSize.height > 0, "\(model.card)")
                if !model.canGoForward { break }
                model.next()
            }
        }
    }

    @Test("every card renders to a 1080 by 1920 image, with filled and with empty data")
    func everyCardRenders() throws {
        for model in [Self.filledModel(), Self.emptyModel()] {
            for card in WrappedCard.allCases {
                let data = try #require(WrappedImageRenderer.cardPNGData(card: card, model: model), "\(card)")
                let size = try #require(Self.pixelSize(of: data))
                #expect(size.width == 1080, "\(card)")
                #expect(size.height == 1920, "\(card)")
            }
        }
    }

    /// Card check for the design review: writes the nine cards as PNG files to a fixed folder in the home
    /// directory. The folder is created if missing; any write failure fails the test. Running the tests
    /// overwrites these files on purpose.
    @Test("card check: the nine cards are written as PNG files for the design review")
    func cardCheck() throws {
        let model = Self.filledModel()
        let names = [
            "01-total", "02-time-saved", "03-top-gestures", "04-top-apps", "05-active-day",
            "06-months", "07-title", "08-tips", "09-summary",
        ]
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("projects/Gesto-local/Gesto-logs/wrapped-cards", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (card, name) in zip(WrappedCard.allCases, names) {
            let data = try #require(WrappedImageRenderer.cardPNGData(card: card, model: model))
            try data.write(to: url.appendingPathComponent("\(name).png"), options: .atomic)
        }
        let written = try FileManager.default.contentsOfDirectory(atPath: url.path)
        #expect(names.allSatisfy { written.contains("\($0).png") })
    }
}
