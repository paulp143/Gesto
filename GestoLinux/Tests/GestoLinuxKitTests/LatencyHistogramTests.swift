import Testing
@testable import GestoLinuxKit

@Suite("LatencyHistogram")
struct LatencyHistogramTests {
    @Test func emptyHasNoPercentile() {
        let histogram = LatencyHistogram()
        #expect(histogram.percentile(0.5) == nil)
        #expect(histogram.count == 0)
        #expect(histogram.summary == "frames=0")
    }

    @Test func percentilesReportBucketUpperBounds() {
        var histogram = LatencyHistogram()
        for _ in 0..<100 { histogram.record(microseconds: 5) }
        histogram.record(microseconds: 95)
        #expect(histogram.count == 101)
        #expect(histogram.percentile(0.5) == 10)
        #expect(histogram.percentile(0.999) == 100)
    }

    @Test func overflowReportsMaximum() {
        var histogram = LatencyHistogram()
        histogram.record(microseconds: 25_000)
        #expect(histogram.percentile(0.99) == 25_000)
        #expect(histogram.maximumMicroseconds == 25_000)
    }

    @Test func negativeClampsToZero() {
        var histogram = LatencyHistogram()
        histogram.record(microseconds: -50)
        #expect(histogram.maximumMicroseconds == 0)
        #expect(histogram.percentile(1) == 10)
    }

    @Test func summaryFormat() {
        var histogram = LatencyHistogram()
        for _ in 0..<10 { histogram.record(microseconds: 5) }
        #expect(histogram.summary == "frames=10 p50<=10µs p99<=10µs p99.9<=10µs max=5µs")
    }
}
