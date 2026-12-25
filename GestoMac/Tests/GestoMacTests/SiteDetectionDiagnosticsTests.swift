#if DEBUG
import GestoCore
import Observation
import os
import Testing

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

    @Test("after the ring wrapped, the median drops the oldest sample")
    func medianAfterWrapAround() {
        var statistics = SiteReadStatistics()
        for milliseconds in 1...65 {
            statistics.record(.milliseconds(milliseconds), detected: true)
        }
        #expect(statistics.count == 65)
        #expect(statistics.last == .milliseconds(65))
        #expect(statistics.maximum == .milliseconds(65))
        // Window is 2...65 ms: the mean of 33 and 34 ms.
        #expect(statistics.median == .microseconds(33_500))
    }

    @Test("median of a full ring without wrap and of an odd, partly filled ring")
    func medianAtAndBelowCapacity() {
        var full = SiteReadStatistics()
        for milliseconds in 1...64 {
            full.record(.milliseconds(milliseconds), detected: true)
        }
        #expect(full.median == .microseconds(32_500))

        var partial = SiteReadStatistics()
        for milliseconds in 1...63 {
            partial.record(.milliseconds(milliseconds), detected: true)
        }
        #expect(partial.median == .milliseconds(32))
    }

    @Test("descending reads are sorted and only the newest 64 count")
    func descendingReadsAreSorted() {
        var statistics = SiteReadStatistics()
        for milliseconds in stride(from: 65, through: 1, by: -1) {
            statistics.record(.milliseconds(milliseconds), detected: true)
        }
        // Window is 64...1 ms (65 ms was evicted), but the maximum keeps it.
        #expect(statistics.median == .microseconds(32_500))
        #expect(statistics.maximum == .milliseconds(65))
        #expect(statistics.last == .milliseconds(1))
    }

    @Test("the maximum survives smaller reads")
    func maximumSurvivesSmallerReads() {
        var statistics = SiteReadStatistics()
        statistics.record(.milliseconds(9), detected: true)
        statistics.record(.milliseconds(2), detected: true)
        #expect(statistics.maximum == .milliseconds(9))
        #expect(statistics.last == .milliseconds(2))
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

    @Test("summary names every browser", arguments: [
        (SupportedBrowser.safari, "Safari: keine Messung"),
        (SupportedBrowser.chrome, "Chrome: keine Messung"),
        (SupportedBrowser.brave, "Brave: keine Messung"),
    ])
    func summaryNamesEveryBrowser(_ browser: SupportedBrowser, _ expected: String) {
        #expect(SiteDetectionDiagnostics.summary(for: browser, SiteReadStatistics()) == expected)
    }

    @Test("formatted uses one decimal, a decimal comma and German grouping")
    func formattedGermanNumbers() {
        #expect(SiteDetectionDiagnostics.formatted(.zero) == "0,0 ms")
        #expect(SiteDetectionDiagnostics.formatted(.microseconds(1)) == "0,0 ms")
        #expect(SiteDetectionDiagnostics.formatted(.milliseconds(1234)) == "1.234,0 ms")
    }

    @Test("milliseconds keeps sub-millisecond precision")
    func millisecondsKeepsSubMillisecondPrecision() {
        #expect(abs(SiteDetectionDiagnostics.milliseconds(.microseconds(1)) - 0.001) < 1e-12)
        #expect(abs(SiteDetectionDiagnostics.milliseconds(.nanoseconds(1)) - 0.000_001) < 1e-12)
    }

    @Test("reset clears every value, keeps the switch and starts counting again")
    func resetDetails() {
        let diagnostics = SiteDetectionDiagnostics()
        diagnostics.isManualAccessibilityEnabled = false
        diagnostics.record(browser: .chrome, duration: .milliseconds(9), detected: true)
        diagnostics.reset()

        let cleared = diagnostics.statistics(for: .chrome)
        #expect(cleared.last == nil)
        #expect(cleared.maximum == nil)
        #expect(cleared.median == nil)
        #expect(diagnostics.isManualAccessibilityEnabled == false)

        diagnostics.record(browser: .chrome, duration: .milliseconds(2), detected: false)
        let restarted = diagnostics.statistics(for: .chrome)
        #expect(restarted.count == 1)
        #expect(restarted.maximum == .milliseconds(2))
        #expect(restarted.median == .milliseconds(2))
    }

    @Test("record, reset and the switch notify observers, so the menu updates")
    func changesNotifyObservers() {
        let diagnostics = SiteDetectionDiagnostics()
        let changes = OSAllocatedUnfairLock(initialState: 0)

        withObservationTracking {
            _ = diagnostics.statistics(for: .chrome)
        } onChange: {
            changes.withLock { $0 += 1 }
        }
        diagnostics.record(browser: .chrome, duration: .milliseconds(1), detected: true)
        #expect(changes.withLock { $0 } == 1)

        withObservationTracking {
            _ = diagnostics.statistics(for: .chrome)
        } onChange: {
            changes.withLock { $0 += 1 }
        }
        diagnostics.reset()
        #expect(changes.withLock { $0 } == 2)

        withObservationTracking {
            _ = diagnostics.isManualAccessibilityEnabled
        } onChange: {
            changes.withLock { $0 += 1 }
        }
        diagnostics.isManualAccessibilityEnabled = false
        #expect(changes.withLock { $0 } == 3)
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
        let tap = MacGestureEventTap(siteSource: measuring, blockState: .unblocked, isGestureDialogFrontmost: { _ in false }, onGesture: { _ in })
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
            isGestureDialogFrontmost: { _ in false },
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
            isGestureDialogFrontmost: { _ in false },
            onGesture: { _ in }
        )
        for event in rightStroke() { _ = tap.process(event) }
        #expect(diagnostics.statistics(for: .safari).count == 0)
    }

    /// The browser that is frontmost; a test changes it while a read is running.
    @MainActor
    private final class FrontmostBox {
        var browser: SupportedBrowser?

        init(_ browser: SupportedBrowser?) {
            self.browser = browser
        }
    }

    /// Inner source that switches the frontmost browser while it reads, like a user changing app.
    @MainActor
    private final class SwitchingSource: ActiveSiteSource {
        private let frontmost: FrontmostBox
        private let switchTo: SupportedBrowser

        init(frontmost: FrontmostBox, switchTo: SupportedBrowser) {
            self.frontmost = frontmost
            self.switchTo = switchTo
        }

        func currentHost() -> String? {
            frontmost.browser = switchTo
            return "docs.example.com"
        }
    }

    @Test("the browser is taken before the read, so a switch during the read does not move the sample")
    func browserIsTakenBeforeTheRead() {
        let frontmost = FrontmostBox(.chrome)
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: SwitchingSource(frontmost: frontmost, switchTo: .safari),
            browser: { frontmost.browser },
            diagnostics: diagnostics
        )
        _ = measuring.currentHost()
        #expect(diagnostics.statistics(for: .chrome).count == 1)
        #expect(diagnostics.statistics(for: .safari).count == 0)
    }
}
@MainActor
@Suite("Measuring site source pages")
struct MeasuringSiteSourcePageTests {
    @Test("the page of the inner source is returned unchanged, with its path")
    func returnsInnerPage() {
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "docs.example.com", path: "/a/b"),
            browser: { .safari },
            diagnostics: SiteDetectionDiagnostics()
        )
        #expect(measuring.currentPage() == ActivePage(host: "docs.example.com", path: "/a/b"))
    }

    @Test("a page read asks the inner source for the page once and never for the host")
    func readsInnerPageOnce() {
        let inner = FakeActiveSiteSource(host: "docs.example.com", path: "/a")
        let measuring = MeasuringSiteSource(
            wrapping: inner,
            browser: { .safari },
            diagnostics: SiteDetectionDiagnostics()
        )
        _ = measuring.currentPage()
        #expect(inner.pageReadCount == 1)
        #expect(inner.readCount == 0)
    }

    @Test("a page read records one sample with the duration and the detected flag")
    func recordsOneSample() {
        let start = ContinuousClock.now
        let clock = StepClock([start, start + .milliseconds(9)])
        let diagnostics = SiteDetectionDiagnostics()
        let measuring = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "example.com", path: "/a"),
            browser: { .chrome },
            diagnostics: diagnostics,
            now: { clock.next() }
        )
        _ = measuring.currentPage()
        #expect(diagnostics.statistics(for: .chrome).count == 1)
        #expect(diagnostics.statistics(for: .chrome).detectedCount == 1)
        #expect(diagnostics.statistics(for: .chrome).last == .milliseconds(9))
    }

    @Test("an unreadable page counts as not detected, and no browser records nothing")
    func undetectedAndNoBrowser() {
        let diagnostics = SiteDetectionDiagnostics()
        let undetected = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: nil),
            browser: { .safari },
            diagnostics: diagnostics
        )
        #expect(undetected.currentPage() == nil)
        #expect(diagnostics.statistics(for: .safari).count == 1)
        #expect(diagnostics.statistics(for: .safari).detectedCount == 0)

        let noBrowser = MeasuringSiteSource(
            wrapping: FakeActiveSiteSource(host: "example.com", path: "/a"),
            browser: { nil },
            diagnostics: diagnostics
        )
        #expect(noBrowser.currentPage() == ActivePage(host: "example.com", path: "/a"))
        #expect(diagnostics.statistics(for: .safari).count == 1)
    }
}

#endif
