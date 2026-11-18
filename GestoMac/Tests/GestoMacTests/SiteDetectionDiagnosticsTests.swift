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
#endif
