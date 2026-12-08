import Foundation
import Testing

@Suite("StatisticsLocation")
struct StatisticsLocationTests {
    @Test("the folder sits under the bundle identifier in Application Support")
    func composesPath() {
        let support = URL(fileURLWithPath: "/tmp/AppSupport", isDirectory: true)
        let directory = StatisticsLocation.directory(bundleIdentifier: "com.gesto.app.debug", applicationSupport: support)
        #expect(directory?.path == "/tmp/AppSupport/com.gesto.app.debug/Statistics")
    }

    @Test("the live location is a Statistics folder inside Application Support")
    func liveLocationEndsWithStatistics() {
        let location = StatisticsLocation.live()
        #expect(location?.lastPathComponent == "Statistics")
        #expect(location?.path.contains("Application Support") == true)
    }

    @Test("no Application Support folder gives no location")
    func nilApplicationSupportGivesNil() {
        #expect(StatisticsLocation.directory(bundleIdentifier: "com.gesto.app", applicationSupport: nil) == nil)
    }

    @Test("a missing bundle identifier falls back to the release identifier")
    func nilBundleIdentifierUsesReleaseID() {
        let support = URL(fileURLWithPath: "/tmp/AppSupport", isDirectory: true)
        let directory = StatisticsLocation.directory(bundleIdentifier: nil, applicationSupport: support)
        #expect(directory?.path == "/tmp/AppSupport/com.gesto.app/Statistics")
    }
}
