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
private func event(
    _ phase: PointerEvent.Phase,
    _ x: Double,
    _ y: Double,
    button: PointerButton = .secondary,
    t: Double = 0
) -> PointerEvent {
    PointerEvent(phase, button: button, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Right-going secondary-button stroke from (100, 100) to (300, 100): down, drags, up.
private func rightStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100 + Double(index) * 20, 100, t: Double(index) * 0.008))
    }
    events.append(event(.up, 300, 100, t: 0.08))
    return events
}

/// Hands out the scripted instants in order, so a test controls the measured duration.
@MainActor
private final class StepClock {
    var instants: [ContinuousClock.Instant]

    init(_ instants: [ContinuousClock.Instant]) {
        self.instants = instants
    }

    func next() -> ContinuousClock.Instant {
        instants.removeFirst()
    }
}

@MainActor
@Suite("Measuring site source")
struct MeasuringSiteSourceTests {
    @Test("returns the inner host unchanged")
    func returnsInnerHostUnchanged() {
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "docs.example.com"),
            browser: { .safari },
            diagnostics: SiteDetectionDiagnostics()
        )
        #expect(measuring.currentHost() == "docs.example.com")
    }

    @Test("reads the inner source once per call")
    func readsInnerOnce() {
        let inner = FakeActiveSiteSource(host: "docs.example.com")
        let measuring = MeasuringSiteSource(
            wrapping: inner,
            browser: { .safari },
            diagnostics: SiteDetectionDiagnostics()
        )
        _ = measuring.currentHost()
        #expect(inner.readCount == 1)
    }

    @Test("records the duration between the two clock reads")
    func recordsDuration() {
        let start = ContinuousClock.now
        let clock = StepClock([start, start + .milliseconds(7)])
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "docs.example.com"),
            browser: { .safari },
            diagnostics: diagnostics,
            now: { clock.next() }
        )
        _ = measuring.currentHost()
        #expect(diagnostics.statistics(for: .safari).last == .milliseconds(7))
    }

    @Test("a nil host counts as a read that was not detected")
    func nilHostIsUndetected() {
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: nil),
            browser: { .safari },
            diagnostics: diagnostics
        )
        #expect(measuring.currentHost() == nil)
        #expect(diagnostics.statistics(for: .safari).count == 1)
        #expect(diagnostics.statistics(for: .safari).detectedCount == 0)
    }

    @Test("no supported browser records nothing but still returns the host")
    func noBrowserRecordsNothing() {
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "docs.example.com"),
            browser: { nil },
            diagnostics: diagnostics
        )
        #expect(measuring.currentHost() == "docs.example.com")
        for browser in SupportedBrowser.allCases {
            #expect(diagnostics.statistics(for: browser).count == 0)
        }
    }

    @Test("a tap that does not check sites measures nothing")
    func tapUnblockedMeasuresNothing() {
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "example.com"),
            browser: { .safari },
            diagnostics: diagnostics
        )
        let tap = MacGestureEventTap(siteSource: measuring, blockState: .unblocked, onGesture: { _ in })
        for event in rightStroke() { _ = tap.process(event) }
        #expect(diagnostics.statistics(for: .safari).count == 0)
    }

    @Test("a tap measures once per press, not per drag")
    func tapMeasuresOncePerPress() {
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "other.org"),
            browser: { .safari },
            diagnostics: diagnostics
        )
        let tap = MacGestureEventTap(
            siteSource: measuring,
            blockState: GestureBlockState(sitesToCheck: ["example.com"]),
            onGesture: { _ in }
        )
        for event in rightStroke() { _ = tap.process(event) }
        #expect(diagnostics.statistics(for: .safari).count == 1)
        for event in rightStroke() { _ = tap.process(event) }
        #expect(diagnostics.statistics(for: .safari).count == 2)
    }

    @Test("a disabled app is not read, so nothing is measured")
    func tapBlockedAppMeasuresNothing() {
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "example.com"),
            browser: { .safari },
            diagnostics: diagnostics
        )
        let tap = MacGestureEventTap(
            siteSource: measuring,
            blockState: GestureBlockState(isFrontmostAppDisabled: true, sitesToCheck: ["example.com"]),
            onGesture: { _ in }
        )
        for event in rightStroke() { _ = tap.process(event) }
        #expect(diagnostics.statistics(for: .safari).count == 0)
    }
}
#endif
