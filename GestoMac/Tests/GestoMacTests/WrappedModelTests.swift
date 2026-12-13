import Foundation
import GestoCore
import Testing

/// Counts export calls and returns a fixed result.
@MainActor
private final class FakeExporter: WrappedExporting {
    let result: Bool
    private(set) var calls = 0

    init(result: Bool) {
        self.result = result
    }

    func export(_ model: WrappedModel) -> Bool {
        calls += 1
        return result
    }
}

/// Returns the given results in order, one per export call.
@MainActor
private final class SequenceExporter: WrappedExporting {
    private var results: [Bool]

    init(results: [Bool]) {
        self.results = results
    }

    func export(_ model: WrappedModel) -> Bool {
        results.isEmpty ? false : results.removeFirst()
    }
}

@Suite("WrappedModel")
@MainActor
struct WrappedModelTests {
    private static func report() -> WrappedReport {
        WrappedReport(
            period: WrappedPeriod(year: 2027)!,
            totalGestures: 100,
            countedDays: 330,
            topGestures: [GestureUsage(gesture: Gesture(.left), count: 90, share: 0.9, mainAction: .builtIn(.back))],
            topApps: [AppUsage(bundleIdentifier: "com.apple.Safari", count: 50, share: 0.5)],
            mostActiveDay: nil,
            longestStreak: nil,
            months: [],
            ringLaunches: 0,
            topRingApps: [],
            titleProfile: WrappedTitleProfile(total: 100),
            title: .navigator,
            tips: []
        )
    }

    private static func model(exporter: FakeExporter = FakeExporter(result: true)) -> WrappedModel {
        WrappedModel(
            report: report(),
            appName: { $0 == "com.apple.Safari" ? "Safari" : nil },
            userShortcutTitles: ["id-1": "Reload Window"],
            exporter: exporter
        )
    }

    @Test("the model starts on the first card and cannot go back from it")
    func startsOnFirstCard() {
        let model = Self.model()
        #expect(model.card == .total)
        #expect(!model.canGoBack)
        model.previous()
        #expect(model.card == .total)
    }

    @Test("next walks through all nine cards and stops at the summary")
    func walksThroughCards() {
        let model = Self.model()
        var seen: [WrappedCard] = [model.card]
        while model.canGoForward {
            model.next()
            seen.append(model.card)
        }
        #expect(seen == WrappedCard.allCases)
        model.next()
        #expect(model.card == .summary)
    }

    @Test("the primary button says Next, and Save as PNG on the summary")
    func primaryButtonTitle() {
        let model = Self.model()
        #expect(model.primaryButtonTitle == "Next")
        while model.card != .summary {
            model.next()
        }
        #expect(model.primaryButtonTitle == "Save as PNG")
    }

    @Test("the primary action goes to the exporter only on the summary")
    func primaryActionExports() {
        let exporter = FakeExporter(result: true)
        let model = Self.model(exporter: exporter)
        model.primaryAction()
        #expect(exporter.calls == 0)
        #expect(model.card == .timeSaved)
        while model.card != .summary {
            model.next()
        }
        model.primaryAction()
        #expect(exporter.calls == 1)
        #expect(model.exportState == .saved)
    }

    @Test("a failed export sets the failed state")
    func failedExport() {
        let exporter = FakeExporter(result: false)
        let model = Self.model(exporter: exporter)
        while model.card != .summary {
            model.next()
        }
        model.export()
        #expect(exporter.calls == 1)
        #expect(model.exportState == .failed)
    }

    @Test("after a failed export, a second export can succeed")
    func exportRetry() {
        let model = WrappedModel(
            report: Self.report(),
            appName: { _ in nil },
            userShortcutTitles: [:],
            exporter: SequenceExporter(results: [false, true])
        )
        while model.card != .summary {
            model.next()
        }
        model.export()
        #expect(model.exportState == .failed)
        model.export()
        #expect(model.exportState == .saved)
    }

    @Test("app names are resolved once, unknown bundles fall back to the identifier")
    func appNames() {
        let model = Self.model()
        #expect(model.appName("com.apple.Safari") == "Safari")
        #expect(model.appName("com.example.unknown") == "com.example.unknown")
        #expect(model.appNames["com.apple.Safari"] == "Safari")
    }

    @Test("the shortcut titles resolved at open are kept")
    func shortcutTitles() {
        let model = Self.model()
        #expect(model.userShortcutTitles == ["id-1": "Reload Window"])
    }
}
