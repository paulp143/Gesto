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
#endif
