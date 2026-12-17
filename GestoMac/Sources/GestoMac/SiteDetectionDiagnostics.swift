#if DEBUG
import Foundation
import GestoCore
import Observation

/// Per-browser aggregate of gate site reads for manual test #114 (Debug builds only). Fixed
/// storage: recording never allocates. Holds no host, only durations and detected yes/no.
struct SiteReadStatistics: Equatable, Sendable {
    /// Number of recent reads kept for the median.
    static let sampleCapacity = 64

    private(set) var count = 0
    private(set) var detectedCount = 0
    private(set) var last: Duration?
    private(set) var maximum: Duration?
    private var samples = [Duration](repeating: .zero, count: SiteReadStatistics.sampleCapacity)
    private var nextSample = 0
    private var filledSamples = 0

    init() {}

    /// Adds one read. `maximum` covers every read, the median only the last `sampleCapacity`.
    mutating func record(_ duration: Duration, detected: Bool) {
        count += 1
        if detected { detectedCount += 1 }
        last = duration
        maximum = max(maximum ?? duration, duration)
        samples[nextSample] = duration
        nextSample = (nextSample + 1) % Self.sampleCapacity
        filledSamples = min(filledSamples + 1, Self.sampleCapacity)
    }

    /// Median of the last `sampleCapacity` reads; the mean of the middle two for an even number;
    /// `nil` if empty. Sorts a copy, so call it for display only, never on the event path.
    var median: Duration? {
        guard filledSamples > 0 else { return nil }
        let sorted = samples[0..<filledSamples].sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }
}

/// Debug state for manual test #114: read statistics per browser and a runtime switch for
/// `AXManualAccessibility`. Not persisted; every launch starts with the switch on and no data.
@MainActor
@Observable
final class SiteDetectionDiagnostics {
    static let headerTitle = "Seitenerkennung (Test #114)"
    static let manualAccessibilityToggleTitle = "AXManualAccessibility setzen (Chromium, Electron)"
    static let resetTitle = "Messwerte zurücksetzen"

    /// Off: no reader sets `AXManualAccessibility`, neither the site readers nor the selection reader (#307).
    /// A browser that already got it keeps its Accessibility tree until it is restarted.
    var isManualAccessibilityEnabled = true
    private(set) var statistics: [SupportedBrowser: SiteReadStatistics]

    init() {
        statistics = Self.emptyStatistics()
    }

    /// Rule for both site readers: the browser's own setting, and the debug switch.
    func allowsManualAccessibility(for browser: SupportedBrowser) -> Bool {
        browser.enablesManualAccessibility && isManualAccessibilityEnabled
    }

    func record(browser: SupportedBrowser, duration: Duration, detected: Bool) {
        statistics[browser, default: SiteReadStatistics()].record(duration, detected: detected)
    }

    func reset() {
        statistics = Self.emptyStatistics()
    }

    func statistics(for browser: SupportedBrowser) -> SiteReadStatistics {
        statistics[browser] ?? SiteReadStatistics()
    }

    /// Menu line, e.g. "Chrome: 12 Messungen, erkannt 11/12, Median 3,1 ms, max 18,4 ms, letzte 2,9 ms",
    /// or "Chrome: keine Messung".
    static func summary(for browser: SupportedBrowser, _ statistics: SiteReadStatistics) -> String {
        let name = displayName(for: browser)
        guard statistics.count > 0,
              let median = statistics.median,
              let maximum = statistics.maximum,
              let last = statistics.last else {
            return "\(name): keine Messung"
        }
        let reads = statistics.count == 1 ? "1 Messung" : "\(statistics.count) Messungen"
        return "\(name): \(reads), erkannt \(statistics.detectedCount)/\(statistics.count), "
            + "Median \(formatted(median)), max \(formatted(maximum)), letzte \(formatted(last))"
    }

    static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1_000 + Double(parts.attoseconds) / 1_000_000_000_000_000
    }

    /// One decimal place, German decimal comma, e.g. "2,5 ms".
    static func formatted(_ duration: Duration) -> String {
        let value = milliseconds(duration).formatted(
            .number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))
        )
        return "\(value) ms"
    }

    private static func displayName(for browser: SupportedBrowser) -> String {
        switch browser {
        case .safari: "Safari"
        case .chrome: "Chrome"
        case .brave: "Brave"
        }
    }

    private static func emptyStatistics() -> [SupportedBrowser: SiteReadStatistics] {
        Dictionary(uniqueKeysWithValues: SupportedBrowser.allCases.map { ($0, SiteReadStatistics()) })
    }
}

/// Debug decorator for the gate reader (manual test #114): times every read and records only
/// browser, duration and detected yes/no. Never stores or logs the host or the path.
@MainActor
final class MeasuringSiteSource: ActiveSiteSource {
    private let inner: any ActiveSiteSource
    private let browser: @MainActor () -> SupportedBrowser?
    private let diagnostics: SiteDetectionDiagnostics
    private let now: @MainActor () -> ContinuousClock.Instant

    /// - Parameter browser: The frontmost supported browser, `nil` for any other app (then nothing is recorded).
    init(
        wrapping inner: any ActiveSiteSource,
        browser: @escaping @MainActor () -> SupportedBrowser?,
        diagnostics: SiteDetectionDiagnostics,
        now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.inner = inner
        self.browser = browser
        self.diagnostics = diagnostics
        self.now = now
    }

    func currentHost() -> String? {
        measure { inner.currentHost() }
    }

    /// Forwarded to the inner source (not the protocol default), so a path read reaches the real reader.
    func currentPage() -> ActivePage? {
        measure { inner.currentPage() }
    }

    private func measure<Value>(_ read: () -> Value?) -> Value? {
        // Asked before the read: the sample belongs to the browser that is read, even if the user
        // switches app while a slow read is running.
        let measured = browser()
        let start = now()
        let value = read()
        let end = now()
        if let measured {
            diagnostics.record(browser: measured, duration: end - start, detected: value != nil)
        }
        return value
    }
}
#endif
