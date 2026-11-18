import Foundation
import Testing

@MainActor
@Suite("Foreground app tracker")
struct ForegroundAppTrackerTests {
    private let own = "com.paulp143.gesto"

    private func makeTracker(
        initial: String?,
        resolve: @escaping @MainActor (String) -> pid_t? = { _ in 42 }
    ) -> ForegroundAppTracker {
        ForegroundAppTracker(ownBundleIdentifier: "com.paulp143.gesto", initialBundleIdentifier: initial, processIdentifier: resolve)
    }

    @Test("an initial foreign app sets both properties")
    func initialForeignSetsBoth() {
        let tracker = makeTracker(initial: "com.apple.Safari")
        #expect(tracker.frontmostBundleIdentifier == "com.apple.Safari")
        #expect(tracker.lastForeignBundleIdentifier == "com.apple.Safari")
    }

    @Test("an initial Gesto keeps the last foreign app nil")
    func initialOwnKeepsForeignNil() {
        let tracker = makeTracker(initial: own)
        #expect(tracker.frontmostBundleIdentifier == own)
        #expect(tracker.lastForeignBundleIdentifier == nil)
    }

    @Test("Gesto's own activation keeps the last foreign app, case-insensitively")
    func ownActivationKeepsLastForeign() {
        let tracker = makeTracker(initial: "com.apple.Safari")
        tracker.recordActivation(bundleIdentifier: "COM.PAULP143.GESTO")
        #expect(tracker.frontmostBundleIdentifier == "COM.PAULP143.GESTO")
        #expect(tracker.lastForeignBundleIdentifier == "com.apple.Safari")
    }

    @Test("a nil activation clears both")
    func nilActivationClearsBoth() {
        let tracker = makeTracker(initial: "com.apple.Safari")
        tracker.recordActivation(bundleIdentifier: nil)
        #expect(tracker.frontmostBundleIdentifier == nil)
        #expect(tracker.lastForeignBundleIdentifier == nil)
    }

    @Test("lastForeignApplication uses the resolver and returns the identifier and pid")
    func lastForeignApplicationUsesResolver() {
        let tracker = makeTracker(initial: "com.apple.Safari", resolve: { _ in 42 })
        let app = tracker.lastForeignApplication()
        #expect(app?.bundleIdentifier == "com.apple.Safari")
        #expect(app?.pid == 42)
    }

    @Test("lastForeignApplication is nil when the app no longer runs")
    func lastForeignApplicationNilWhenNotRunning() {
        let tracker = makeTracker(initial: "com.apple.Safari", resolve: { _ in nil })
        #expect(tracker.lastForeignApplication() == nil)
    }

    @Test("lastForeignApplication does not resolve without a foreign app")
    func lastForeignApplicationNilWithoutForeignApp() {
        var calls = 0
        let tracker = makeTracker(initial: own, resolve: { _ in calls += 1; return 42 })
        #expect(tracker.lastForeignApplication() == nil)
        #expect(calls == 0)
    }

    @Test("a nil own identifier treats every app as foreign")
    func nilOwnTreatsEveryAppAsForeign() {
        let tracker = ForegroundAppTracker(ownBundleIdentifier: nil, initialBundleIdentifier: own, processIdentifier: { _ in 1 })
        #expect(tracker.lastForeignBundleIdentifier == own)
    }
}
