import Foundation
import GestoCore
import Testing

/// Collects the messages the coordinator would show as an alert.
@MainActor
private final class ErrorLog {
    private(set) var messages: [String] = []

    func record(_ message: String) {
        messages.append(message)
    }
}

/// Everything one coordinator test needs, on a temporary folder and its own defaults suite.
@MainActor
private struct Harness {
    let coordinator: WrappedCoordinator
    let notifications: FakeWrappedNotificationCenter
    let windows: RecordingWrappedWindowFactory
    let errors: ErrorLog
    let defaults: UserDefaults
    let suiteName: String
    let directory: URL

    /// Writes `usage` as the year's file when given, then builds the coordinator for `now`.
    static func make(
        usage: UsageYear?,
        now: UsageDay,
        status: NotificationAuthorization,
        failsToPost: Bool = false,
        grantOnRequest: Bool = true
    ) throws -> Harness {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let usage {
            let data = try UsageFileFormat.encode(usage)
            try data.write(to: directory.appendingPathComponent(UsageFileFormat.fileName(year: usage.year)))
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let date = try #require(calendar.date(from: DateComponents(
            year: now.year, month: now.month, day: now.day, hour: 12
        )))
        let recorder = UsageRecorder(
            store: DirectoryUsageStore(directory: directory),
            timer: NoopUsageFlushTimer(),
            calendar: calendar,
            now: { date },
            context: { UsageContext(bundleIdentifier: nil) },
            isEnabled: true
        )
        let windows = RecordingWrappedWindowFactory()
        let notifications = FakeWrappedNotificationCenter(
            status: status, grantOnRequest: grantOnRequest, failsToPost: failsToPost
        )
        let errors = ErrorLog()
        let suiteName = "wrapped-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let coordinator = WrappedCoordinator(
            recorder: recorder,
            notifications: notifications,
            window: WrappedWindowController(factory: windows),
            stateDefaults: defaults,
            calendar: calendar,
            now: { date },
            bindings: { (ActionBindings(), []) },
            userShortcuts: { [] },
            appName: { _ in nil },
            exporter: SilentWrappedExporter(),
            showError: { errors.record($0) }
        )
        return Harness(
            coordinator: coordinator,
            notifications: notifications,
            windows: windows,
            errors: errors,
            defaults: defaults,
            suiteName: suiteName,
            directory: directory
        )
    }

    /// The state the coordinator stored, read back from the defaults.
    func storedState() throws -> WrappedNotificationState? {
        guard let data = defaults.data(forKey: WrappedCoordinator.stateKey) else { return nil }
        return try JSONDecoder().decode(WrappedNotificationState.self, from: data)
    }

    func cleanUp() {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: directory)
    }
}

@Suite("Wrapped coordinator (issues #217, #219)")
@MainActor
struct WrappedCoordinatorTests {
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> UsageDay {
        UsageDay(year: year, month: month, day: day)!
    }

    /// A 2027 year with one counted gesture in March and one ring launch that must not count.
    private static func usage2027() -> UsageYear {
        let march = day(2027, 3, 10)
        return UsageYear(year: 2027, counts: [
            UsageKey(day: march, gesture: Gesture(.left), action: .builtIn(.back), bundleIdentifier: "com.apple.Safari"): 5,
            UsageKey(day: march, gesture: Gesture.empty, action: .ringLaunch(bundleIdentifier: "com.apple.Safari"), bundleIdentifier: "com.apple.Safari"): 2,
        ])
    }

    @Test("the menu offers the year when it has data")
    func menuOffersYear() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        #expect(harness.coordinator.menu.availableYear == 2027)
    }

    @Test("without data the menu has no entry")
    func menuHiddenWithoutData() async throws {
        let harness = try Harness.make(usage: nil, now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        #expect(harness.coordinator.menu.availableYear == nil)
    }

    @Test("deleting the statistics removes the menu entry")
    func statisticsDeletedClearsMenu() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        try FileManager.default.removeItem(at: harness.directory.appendingPathComponent("usage-2027.json"))
        await harness.coordinator.statisticsDeleted()
        #expect(harness.coordinator.menu.availableYear == nil)
    }

    @Test("the permission is asked once, from 1 November, and recorded")
    func permissionAskedOnce() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 11, 1), status: .notDetermined)
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        await harness.coordinator.refresh()
        #expect(harness.notifications.requestCount == 1)
        #expect(harness.notifications.posts.isEmpty)
        #expect(try harness.storedState()?.permissionRequestedYear == 2027)
    }

    @Test("on 1 December the notification is posted once and the year is recorded")
    func notifiedOnce() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 1), status: .authorized)
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        await harness.coordinator.refresh()
        #expect(harness.notifications.posts.count == 1)
        #expect(harness.notifications.posts.first?.identifier == "wrapped-2027")
        #expect(try harness.storedState()?.notifiedYear == 2027)
    }

    @Test("permission granted on 1 December posts the notification in the same refresh")
    func grantedOnFirstDecemberPosts() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 1), status: .notDetermined)
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        #expect(harness.notifications.requestCount == 1)
        #expect(harness.notifications.posts.count == 1)
        #expect(try harness.storedState()?.notifiedYear == 2027)
    }

    @Test("a permission that is denied is requested once and nothing is posted")
    func deniedPermissionRequestedOnce() async throws {
        let harness = try Harness.make(
            usage: Self.usage2027(), now: Self.day(2027, 12, 1), status: .notDetermined, grantOnRequest: false
        )
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        await harness.coordinator.refresh()
        #expect(harness.notifications.requestCount == 1)
        #expect(harness.notifications.posts.isEmpty)
        #expect(try harness.storedState()?.permissionRequestedYear == 2027)
    }

    @Test("refreshes requested while one runs wait for it, and the policy runs once more, not once per call")
    func coalescedRefreshes() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 1), status: .authorized)
        defer { harness.cleanUp() }
        let box = ContinuationBox()
        harness.notifications.gate = { await withCheckedContinuation { box.continuation = $0 } }
        async let first: Void = harness.coordinator.refresh()
        while box.continuation == nil {
            await Task.yield()
        }
        async let second: Void = harness.coordinator.refresh()
        async let third: Void = harness.coordinator.refresh()
        for _ in 0..<10 {
            await Task.yield()
        }
        harness.notifications.gate = nil
        box.continuation?.resume()
        _ = await (first, second, third)
        #expect(harness.notifications.authorizationCalls == 2)
        #expect(harness.notifications.posts.count == 1)
    }

    @Test("a store that cannot be read shows no menu entry, posts nothing, and opens no window")
    func unreadableStore() async throws {
        let harness = try Harness.make(usage: nil, now: Self.day(2027, 12, 1), status: .authorized)
        defer { harness.cleanUp() }
        try Data("not a usage file".utf8).write(to: harness.directory.appendingPathComponent("usage-2027.json"))
        await harness.coordinator.refresh()
        #expect(harness.coordinator.menu.availableYear == nil)
        #expect(harness.notifications.posts.isEmpty)
        await harness.coordinator.openWrapped(year: 2027)
        #expect(harness.windows.made.isEmpty)
        #expect(harness.errors.messages == [WrappedCoordinator.failureText])
    }

    @Test("gestures in the supported browsers give the browser title")
    func browserTitleUsesTheSupportedBrowsers() async throws {
        #expect(SupportedBrowser.bundleIdentifiers == ["com.apple.Safari", "com.google.Chrome", "com.brave.Browser"])
        // Two directions and an action without a title group, so only the share of the browsers can decide.
        // No app has more than 60 %, so the title is not the one for a single favourite app either.
        let march = Self.day(2027, 3, 10)
        let shares = ["com.apple.Safari": 20, "com.google.Chrome": 20, "com.brave.Browser": 15, "com.example.editor": 45]
        let counts = shares.map { app, count in
            (UsageKey(day: march, gesture: Gesture(.down, .left), action: .builtIn(.save), bundleIdentifier: app), count)
        }
        let usage = UsageYear(year: 2027, counts: Dictionary(uniqueKeysWithValues: counts))
        let harness = try Harness.make(usage: usage, now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }

        await harness.coordinator.openWrapped(year: 2027)

        #expect(harness.errors.messages.isEmpty)
        #expect(harness.windows.made.first?.shownModels.first?.report.title == .browserNative)
    }

    @Test("a failed post does not mark the year, so the next refresh tries again")
    func failedPostNotMarked() async throws {
        let harness = try Harness.make(
            usage: Self.usage2027(), now: Self.day(2027, 12, 1), status: .authorized, failsToPost: true
        )
        defer { harness.cleanUp() }
        await harness.coordinator.refresh()
        #expect(harness.notifications.posts.isEmpty)
        #expect(try harness.storedState()?.notifiedYear == nil)
    }

    @Test("two refreshes at the same time post the notification only once")
    func concurrentRefreshPostsOnce() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 1), status: .authorized)
        defer { harness.cleanUp() }
        async let first: Void = harness.coordinator.refresh()
        async let second: Void = harness.coordinator.refresh()
        _ = await (first, second)
        #expect(harness.notifications.posts.count == 1)
    }

    @Test("opening a year with data shows the window")
    func openShowsWindow() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.openWrapped(year: 2027)
        #expect(harness.windows.made.count == 1)
        #expect(harness.windows.made.first?.shownModels.count == 1)
        #expect(harness.errors.messages.isEmpty)
    }

    @Test("opening a year without data shows the error and no window")
    func openWithoutDataShowsError() async throws {
        let harness = try Harness.make(usage: nil, now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.openWrapped(year: 2027)
        #expect(harness.windows.made.isEmpty)
        #expect(harness.errors.messages == [WrappedCoordinator.noDataText])
    }

    @Test("a click on the notification opens its year")
    func notificationClickOpens() async throws {
        let harness = try Harness.make(usage: Self.usage2027(), now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.notificationOpened(identifier: "wrapped-2027")
        #expect(harness.windows.made.first?.shownModels.count == 1)
    }

    @Test("the test notification is posted and leaves the stored state alone")
    func testNotificationKeepsState() async throws {
        let harness = try Harness.make(usage: nil, now: Self.day(2027, 12, 3), status: .authorized)
        defer { harness.cleanUp() }
        await harness.coordinator.sendTestNotification()
        #expect(harness.notifications.posts.map(\.identifier) == ["wrapped-test"])
        #expect(try harness.storedState() == nil)
    }

    @Test("the test notification with denied permission posts nothing and says why")
    func testNotificationDenied() async throws {
        let harness = try Harness.make(usage: nil, now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        await harness.coordinator.sendTestNotification()
        #expect(harness.notifications.posts.isEmpty)
        #expect(harness.errors.messages == [WrappedCoordinator.testDeniedText])
    }

    @Test("the sample preview opens a window without touching the data")
    func samplePreviewOpens() async throws {
        let harness = try Harness.make(usage: nil, now: Self.day(2027, 12, 3), status: .denied)
        defer { harness.cleanUp() }
        harness.coordinator.openSamplePreview()
        #expect(harness.windows.made.first?.shownModels.count == 1)
        #expect(harness.errors.messages.isEmpty)
    }
}
