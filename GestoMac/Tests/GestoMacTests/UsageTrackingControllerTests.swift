import AppKit
import Foundation
import GestoCore
import Testing

/// Site source double: a host the test sets, read through the remembering wrapper.
@MainActor
private final class StubSiteSource: ActiveSiteSource {
    var host: String?

    func currentHost() -> String? { host }
}

/// Timer that never fires: the tests flush explicitly.
@MainActor
private final class IdleFlushTimer: UsageFlushTimer {
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {}
    func cancel() {}
}

/// Store double that writes like the real store, but only after a short delay: a write is still running
/// when the test asks for termination.
private struct DelayedUsageStore: UsageStore {
    let inner: DirectoryUsageStore

    func merge(_ increments: [UsageKey: Int]) throws {
        Thread.sleep(forTimeInterval: 0.3)
        try inner.merge(increments)
    }
    func load(year: Int) throws -> UsageYear { try inner.load(year: year) }
    func years() throws -> [Int] { try inner.years() }
    func earliestDay() throws -> UsageDay? { try inner.earliestDay() }
    func deleteAll() throws { try inner.deleteAll() }
}

/// Store double whose merge takes longer than the termination timeout. Touches no disk.
private struct SlowUsageStore: UsageStore {
    func merge(_ increments: [UsageKey: Int]) throws { Thread.sleep(forTimeInterval: 0.5) }
    func load(year: Int) throws -> UsageYear { UsageYear(year: year) }
    func years() throws -> [Int] { [] }
    func earliestDay() throws -> UsageDay? { nil }
    func deleteAll() throws {}
}

@MainActor
@Suite("UsageTrackingController")
struct UsageTrackingControllerTests {
    /// 2027-03-10 12:00 UTC, which is 2027-03-10 in Berlin.
    private static let fixedNow = ISO8601DateFormatter().date(from: "2027-03-10T12:00:00Z")!

    private static func withTemporaryDirectory(_ body: (URL) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try await body(root)
    }

    /// Mutable app identity for the frontmost-app closure.
    private final class AppBox {
        var bundleIdentifier: String? = "com.apple.Safari"
    }

    private static func makeController(
        store: any UsageStore,
        site: StubSiteSource,
        app: AppBox,
        isEnabled: Bool = true,
        center: NotificationCenter = NotificationCenter()
    ) -> UsageTrackingController {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return UsageTrackingController(
            store: store,
            siteSource: site,
            frontmostBundleIdentifier: { app.bundleIdentifier },
            isEnabled: isEnabled,
            timer: IdleFlushTimer(),
            calendar: calendar,
            now: { fixedNow },
            sleepNotifications: center
        )
    }

    private static func counts(_ controller: UsageTrackingController) async throws -> [UsageKey: Int] {
        try await controller.recorder.read { try $0.load(year: 2027).counts }
    }

    @Test("triggering a press forgets the remembered host")
    func triggerPressedForgetsHost() {
        let site = StubSiteSource()
        site.host = "github.com"
        let controller = Self.makeController(store: DirectoryUsageStore(directory: FileManager.default.temporaryDirectory), site: site, app: AppBox())
        _ = controller.siteMemory.currentHost()
        #expect(controller.siteMemory.lastHost == "github.com")
        controller.triggerPressed()
        #expect(controller.siteMemory.lastHost == nil)
    }

    @Test("a performed gesture is recorded with the frontmost app and the remembered host")
    func gesturePerformedRecordsAppAndRememberedHost() async throws {
        try await Self.withTemporaryDirectory { root in
            let site = StubSiteSource()
            site.host = "github.com"
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: site, app: AppBox())
            _ = controller.siteMemory.currentHost()
            controller.gesturePerformed(Gesture(.left), .builtIn(.back))

            let keys = Array(try await Self.counts(controller).keys)
            #expect(keys.count == 1)
            #expect(keys.first?.action == .builtIn(.back))
            #expect(keys.first?.bundleIdentifier == "com.apple.Safari")
            #expect(keys.first?.site == "github.com")
        }
    }

    @Test("opening the app menu is recorded as openAppMenu")
    func menuOpenedRecordsOpenAppMenu() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox())
            controller.menuOpened(by: Gesture(.down))

            let keys = Array(try await Self.counts(controller).keys)
            #expect(keys.first?.action == .builtIn(.openAppMenu))
            #expect(keys.first?.gesture == Gesture(.down))
        }
    }

    @Test("opening the search menu is recorded as searchMenu, under the gesture that opened it")
    func searchMenuOpenedRecordsSearchMenu() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox())
            controller.searchMenuOpened(by: Gesture(.down, .right))

            let keys = Array(try await Self.counts(controller).keys)
            #expect(keys.first?.action == .builtIn(.searchMenu))
            #expect(keys.first?.gesture == Gesture(.down, .right))
        }
    }

    @Test("opening the function menu is recorded as appFunctionMenu, under the gesture that opened it (issue #318)")
    func functionMenuOpenedRecordsFunctionMenu() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox())
            controller.functionMenuOpened(by: Gesture(.down, .right, .down))

            let keys = Array(try await Self.counts(controller).keys)
            #expect(keys.first?.action == .builtIn(.appFunctionMenu))
            #expect(keys.first?.gesture == Gesture(.down, .right, .down))
        }
    }

    @Test("an app picked in the ring is recorded as a ring launch")
    func ringLaunchedRecordsRingLaunch() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox())
            let mail = try #require(LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail"))
            controller.ringLaunched(mail)

            let keys = Array(try await Self.counts(controller).keys)
            #expect(keys.first?.action == .ringLaunch(bundleIdentifier: "com.apple.mail"))
        }
    }

    @Test("applying settings switches the recorder with the statistics switch")
    func applyTogglesRecorder() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox())
            #expect(controller.recorder.isEnabled)
            controller.apply(GestoSettings(collectsStatistics: false))
            #expect(!controller.recorder.isEnabled)
            controller.apply(GestoSettings(collectsStatistics: true))
            #expect(controller.recorder.isEnabled)
        }
    }

    @Test("going to sleep writes the buffer")
    func sleepNotificationFlushes() async throws {
        try await Self.withTemporaryDirectory { root in
            let center = NotificationCenter()
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox(), center: center)
            controller.gesturePerformed(Gesture(.left), .builtIn(.back))
            #expect(controller.hasPendingCounts)

            center.post(name: NSWorkspace.willSleepNotification, object: nil)
            #expect(!controller.hasPendingCounts)
            let total = try await Self.counts(controller).values.reduce(0, +)
            #expect(total == 1)
        }
    }

    @Test("termination returns within the timeout even when the store hangs")
    func flushBeforeTerminationReturnsWithinTimeoutWithHangingStore() async {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let controller = UsageTrackingController(
            store: SlowUsageStore(),
            siteSource: StubSiteSource(),
            frontmostBundleIdentifier: { "com.apple.Safari" },
            isEnabled: true,
            timer: IdleFlushTimer(),
            calendar: calendar,
            now: { Self.fixedNow },
            sleepNotifications: NotificationCenter()
        )
        controller.gesturePerformed(Gesture(.left), .builtIn(.back))

        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            await controller.flushBeforeTermination(timeout: .milliseconds(200))
        }
        // The store needs 500 ms: returning well before that shows the cap works, and the margin to the
        // 200 ms timeout absorbs a loaded CI runner.
        #expect(elapsed < .milliseconds(450))
        // Let the slow write finish, so no task outlives the test.
        await controller.recorder.flushAndWait()
    }

    @Test("termination waits for a write that is already running, even with an empty buffer")
    func flushBeforeTerminationWaitsForRunningWrite() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(
                store: DelayedUsageStore(inner: DirectoryUsageStore(directory: root)),
                site: StubSiteSource(),
                app: AppBox()
            )
            controller.gesturePerformed(Gesture(.left), .builtIn(.back))
            // The buffer goes to the write chain; the write sleeps, so the buffer is empty while it runs.
            controller.recorder.flush()
            #expect(!controller.hasPendingCounts)

            await controller.flushBeforeTermination()

            // Read the file directly, not through the recorder, so only the termination wait can explain it.
            let loaded = try DirectoryUsageStore(directory: root).load(year: 2027)
            #expect(loaded.counts.values.reduce(0, +) == 1)
        }
    }

    @Test("termination returns at once when nothing is pending")
    func flushBeforeTerminationReturnsImmediatelyWhenIdle() async throws {
        try await Self.withTemporaryDirectory { root in
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox())
            let elapsed = await ContinuousClock().measure {
                await controller.flushBeforeTermination()
            }
            // The default cap is two seconds; an idle controller must not wait for it.
            #expect(elapsed < .milliseconds(500))
        }
    }

    @Test("a sleep notification from another thread flushes on the main actor without trapping")
    func sleepNotificationFromAnotherThreadFlushes() async throws {
        try await Self.withTemporaryDirectory { root in
            let center = NotificationCenter()
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox(), center: center)
            controller.gesturePerformed(Gesture(.left), .builtIn(.back))

            await Task.detached {
                center.post(name: NSWorkspace.willSleepNotification, object: nil)
            }.value
            for _ in 0..<2000 where controller.hasPendingCounts {
                await Task.yield()
            }
            #expect(!controller.hasPendingCounts)
        }
    }

    @Test("the default calendar is Gregorian")
    func defaultCalendarIsGregorian() {
        #expect(UsageTrackingController.defaultCalendar().identifier == .gregorian)
    }

    @Test("invalidate removes the sleep observer")
    func invalidateRemovesObserver() async throws {
        try await Self.withTemporaryDirectory { root in
            let center = NotificationCenter()
            let controller = Self.makeController(store: DirectoryUsageStore(directory: root), site: StubSiteSource(), app: AppBox(), center: center)
            controller.gesturePerformed(Gesture(.left), .builtIn(.back))
            controller.invalidate()

            center.post(name: NSWorkspace.willSleepNotification, object: nil)
            #expect(controller.hasPendingCounts)
        }
    }
}
