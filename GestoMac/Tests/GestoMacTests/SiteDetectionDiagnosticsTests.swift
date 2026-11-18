#if DEBUG
import GestoCore
import Testing
@testable import Gesto

@Suite("Site read statistics")
struct SiteReadStatisticsTests {
    @Test("empty statistics have nothing")
    func emptyHasNothing() {
        let statistics = SiteReadStatistics()
        #expect(statistics.count == 0)
        #expect(statistics.detectedCount == 0)
        #expect(statistics.last == nil)
        #expect(statistics.maximum == nil)
        #expect(statistics.median == nil)
    }

    @Test("records last, maximum and median")
    func recordsLastMaximumMedian() {
        var statistics = SiteReadStatistics()
        statistics.record(.milliseconds(3), detected: true)
        statistics.record(.milliseconds(1), detected: true)
        statistics.record(.milliseconds(2), detected: true)
        #expect(statistics.count == 3)
        #expect(statistics.last == .milliseconds(2))
        #expect(statistics.maximum == .milliseconds(3))
        #expect(statistics.median == .milliseconds(2))
    }

    @Test("even count takes the mean of the middle two")
    func evenCountMedianIsMeanOfMiddle() {
        var statistics = SiteReadStatistics()
        for milliseconds in [1, 2, 3, 4] {
            statistics.record(.milliseconds(milliseconds), detected: true)
        }
        #expect(statistics.median == .microseconds(2500))
    }

    @Test("undetected reads count, but not as detected")
    func undetectedCountsButNotDetected() {
        var statistics = SiteReadStatistics()
        statistics.record(.milliseconds(1), detected: false)
        #expect(statistics.count == 1)
        #expect(statistics.detectedCount == 0)
    }

    @Test("ring keeps the last samples for the median, maximum keeps all")
    func ringKeepsLastSamplesMaximumKeepsAll() {
        var statistics = SiteReadStatistics()
        for _ in 0..<10 {
            statistics.record(.milliseconds(100), detected: true)
        }
        for _ in 0..<SiteReadStatistics.sampleCapacity {
            statistics.record(.milliseconds(1), detected: true)
        }
        #expect(statistics.count == 74)
        #expect(statistics.maximum == .milliseconds(100))
        #expect(statistics.median == .milliseconds(1))
    }
}
@MainActor
@Suite("Site detection diagnostics")
struct SiteDetectionDiagnosticsTests {
    @Test("manual accessibility follows the browser setting and the debug switch")
    func manualAccessibilityRule() {
        let diagnostics = SiteDetectionDiagnostics()
        #expect(diagnostics.allowsManualAccessibility(for: .safari) == false)
        #expect(diagnostics.allowsManualAccessibility(for: .chrome) == true)
        #expect(diagnostics.allowsManualAccessibility(for: .brave) == true)

        diagnostics.isManualAccessibilityEnabled = false
        #expect(diagnostics.allowsManualAccessibility(for: .safari) == false)
        #expect(diagnostics.allowsManualAccessibility(for: .chrome) == false)
        #expect(diagnostics.allowsManualAccessibility(for: .brave) == false)
    }

    @Test("a record touches only its browser")
    func recordTouchesOnlyItsBrowser() {
        let diagnostics = SiteDetectionDiagnostics()
        diagnostics.record(browser: .chrome, duration: .milliseconds(5), detected: true)
        #expect(diagnostics.statistics(for: .chrome).count == 1)
        #expect(diagnostics.statistics(for: .safari).count == 0)
        #expect(diagnostics.statistics(for: .brave).count == 0)
    }

    @Test("reset clears all browsers")
    func resetClearsAll() {
        let diagnostics = SiteDetectionDiagnostics()
        for browser in SupportedBrowser.allCases {
            diagnostics.record(browser: browser, duration: .milliseconds(1), detected: true)
        }
        diagnostics.reset()
        for browser in SupportedBrowser.allCases {
            #expect(diagnostics.statistics(for: browser).count == 0)
        }
    }

    @Test("milliseconds conversion")
    func millisecondsConversion() {
        #expect(SiteDetectionDiagnostics.milliseconds(.microseconds(2500)) == 2.5)
        #expect(SiteDetectionDiagnostics.milliseconds(.seconds(1)) == 1000)
    }

    @Test("summary without measurements")
    func summaryEmpty() {
        #expect(SiteDetectionDiagnostics.summary(for: .safari, SiteReadStatistics()) == "Safari: keine Messung")
    }

    @Test("summary with one measurement")
    func summarySingular() {
        var statistics = SiteReadStatistics()
        statistics.record(.milliseconds(2), detected: true)
        #expect(
            SiteDetectionDiagnostics.summary(for: .safari, statistics)
                == "Safari: 1 Messung, erkannt 1/1, Median 2,0 ms, max 2,0 ms, letzte 2,0 ms"
        )
    }

    @Test("summary with several measurements")
    func summaryPlural() {
        var statistics = SiteReadStatistics()
        statistics.record(.microseconds(1250), detected: true)
        statistics.record(.milliseconds(3), detected: false)
        #expect(
            SiteDetectionDiagnostics.summary(for: .safari, statistics)
                == "Safari: 2 Messungen, erkannt 1/2, Median 2,1 ms, max 3,0 ms, letzte 3,0 ms"
        )
    }
}
#endif
