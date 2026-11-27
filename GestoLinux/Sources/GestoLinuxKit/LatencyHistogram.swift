/// Fixed-bucket latency histogram: 10 µs buckets up to 10 ms plus one overflow bucket.
///
/// Recording is O(1) and allocation-free; the buckets are allocated once in `init`. The spike uses
/// it to measure the latency Gesto adds between the kernel's event timestamp and the twin write.
public struct LatencyHistogram: Sendable {
    public static let bucketWidthMicroseconds = 10
    public static let bucketCount = 1000

    private var buckets: [Int]
    public private(set) var count = 0
    public private(set) var maximumMicroseconds = 0

    public init() {
        buckets = [Int](repeating: 0, count: Self.bucketCount + 1)
    }

    /// Negative values count as 0; values of 10 ms and more land in the overflow bucket.
    public mutating func record(microseconds: Int) {
        let value = max(0, microseconds)
        buckets[min(value / Self.bucketWidthMicroseconds, Self.bucketCount)] += 1
        count += 1
        maximumMicroseconds = max(maximumMicroseconds, value)
    }

    /// Upper bound of the bucket that holds `fraction` (0...1) of the samples. The overflow bucket
    /// reports the maximum. `nil` if nothing was recorded.
    public func percentile(_ fraction: Double) -> Int? {
        guard count > 0 else { return nil }
        let target = max(1, Int((Double(count) * min(max(fraction, 0), 1)).rounded(.up)))
        var seen = 0
        for (index, samples) in buckets.enumerated() {
            seen += samples
            if seen >= target {
                return index == Self.bucketCount ? maximumMicroseconds : (index + 1) * Self.bucketWidthMicroseconds
            }
        }
        return maximumMicroseconds
    }

    /// "frames=N p50<=Xµs p99<=Yµs p99.9<=Zµs max=Mµs", or "frames=0" when empty.
    public var summary: String {
        guard let p50 = percentile(0.5), let p99 = percentile(0.99), let p999 = percentile(0.999) else {
            return "frames=0"
        }
        return "frames=\(count) p50<=\(p50)µs p99<=\(p99)µs p99.9<=\(p999)µs max=\(maximumMicroseconds)µs"
    }
}
