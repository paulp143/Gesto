import GestoCore
import Testing

#if DEBUG
@Suite("WrappedSampleData (Debug preview)")
struct WrappedSampleDataTests {
    @Test("the sample report fills every card: top lists, eleven months, a streak, tips")
    func sampleFillsEveryCard() {
        let report = WrappedSampleData.report()
        #expect(report.totalGestures > 0)
        #expect(report.topGestures.count == WrappedReportBuilder.topGestureLimit)
        #expect(report.topApps.count == WrappedReportBuilder.topAppLimit)
        #expect(report.topRingApps.count > 0)
        #expect(report.mostActiveDay != nil)
        #expect((report.longestStreak?.length ?? 0) >= 2)
        #expect(report.months.count == 11)
        #expect(report.tips.count == WrappedTips.maximumCount)
        #expect(report.averagePerDay > 0)
    }
}
#endif
