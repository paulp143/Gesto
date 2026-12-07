import Foundation
import Testing
@testable import GestoCore

/// Timer double: remembers one action, `fire()` runs it.
@MainActor
final class FakeFlushTimer: UsageFlushTimer {
    private(set) var scheduleCount = 0
    private(set) var cancelCount = 0
    private var action: (@MainActor () -> Void)?

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {
        scheduleCount += 1
        self.action = action
    }

    func cancel() {
        cancelCount += 1
        action = nil
    }

    var isArmed: Bool { action != nil }

    func fire() {
        let action = self.action
        self.action = nil
        action?()
    }
}

/// Store double whose every call fails.
struct FailingUsageStore: UsageStore {
    func merge(_ increments: [UsageKey: Int]) throws { throw UsageFileError.malformed }
    func load(year: Int) throws -> UsageYear { throw UsageFileError.malformed }
    func years() throws -> [Int] { throw UsageFileError.malformed }
    func earliestDay() throws -> UsageDay? { throw UsageFileError.malformed }
    func deleteAll() throws { throw UsageFileError.malformed }
}

@MainActor
@Suite("UsageRecorder")
struct UsageRecorderTests {
    /// 2027-03-10 12:00 UTC, which is 2027-03-10 in Berlin.
    private static let fixedNow = ISO8601DateFormatter().date(from: "2027-03-10T12:00:00Z")!

    private static func berlinCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    /// A fresh directory per test, removed again by `body`.
    private static func withTemporaryDirectory(_ body: (URL) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try await body(root)
    }

    /// Mutable context for the recorder, read on each record.
    private final class ContextBox {
        var context = UsageContext(bundleIdentifier: "com.apple.Safari", siteHost: nil)
    }

    private static func makeRecorder(
        store: any UsageStore,
        timer: FakeFlushTimer,
        context: ContextBox,
        isEnabled: Bool = true
    ) -> UsageRecorder {
        UsageRecorder(
            store: store,
            timer: timer,
            calendar: berlinCalendar(),
            now: { fixedNow },
            context: { context.context },
            isEnabled: isEnabled
        )
    }

    private static func counts(_ recorder: UsageRecorder) async throws -> [UsageKey: Int] {
        try await recorder.read { try $0.load(year: 2027).counts }
    }

    @Test("a disabled recorder records nothing and arms no timer")
    func disabledRecordsNothing() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox(), isEnabled: false)
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            #expect(recorder.pendingKeyCount == 0)
            #expect(timer.scheduleCount == 0)
        }
    }

    @Test("the timer is armed once per empty-to-non-empty transition")
    func timerArmedOncePerEmptyToNonEmpty() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            recorder.record(gesture: Gesture(.up), action: .builtIn(.undo))
            #expect(timer.scheduleCount == 1)

            recorder.flush()
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            #expect(timer.scheduleCount == 2)
        }
    }

    @Test("flush merges exactly the buffer and clears it")
    func flushMergesBufferAndClears() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            #expect(recorder.pendingKeyCount == 1)

            recorder.flush()
            #expect(recorder.pendingKeyCount == 0)
            #expect(timer.cancelCount >= 1)
            let loaded = try await Self.counts(recorder)
            #expect(loaded.values.reduce(0, +) == 2)
        }
    }

    @Test("ordering: merge, delete, merge leaves only the last batch")
    func orderingMergeDeleteMerge() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            recorder.flush()
            try await recorder.deleteAll()
            recorder.record(gesture: Gesture(.up), action: .builtIn(.undo))
            await recorder.flushAndWait()

            let loaded = try await Self.counts(recorder)
            #expect(loaded.count == 1)
            #expect(loaded.keys.first?.action == .builtIn(.undo))
        }
    }

    @Test("setEnabled(false) drops the buffer and cancels the timer, files stay")
    func setEnabledFalseDropsBuffer() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            recorder.flush()
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))

            recorder.setEnabled(false)
            #expect(recorder.pendingKeyCount == 0)
            #expect(!timer.isArmed)
            #expect(!recorder.isEnabled)
            let loaded = try await Self.counts(recorder)
            #expect(loaded.values.reduce(0, +) == 1)
        }
    }

    @Test("read sees the data flushed before it")
    func readSeesFlushedData() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            let total = try await recorder.read { try $0.load(year: 2027).counts.values.reduce(0, +) }
            #expect(total == 1)
        }
    }

    @Test("the site is normalized, and an IP address is dropped")
    func siteNormalized() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let context = ContextBox()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: context)

            context.context = UsageContext(bundleIdentifier: "com.apple.Safari", siteHost: "WWW.GitHub.com")
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            context.context = UsageContext(bundleIdentifier: "com.apple.Safari", siteHost: "192.168.0.1")
            recorder.record(gesture: Gesture(.up), action: .builtIn(.undo))

            let sites = Set(try await Self.counts(recorder).keys.map(\.site))
            #expect(sites == [DisabledSites.normalized("WWW.GitHub.com")?.host, nil])
        }
    }

    @Test("a ring launch is keyed with the empty gesture and the ringLaunch action")
    func ringLaunchKey() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            let safari = try #require(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari"))
            recorder.recordRingLaunch(safari)

            let keys = Array(try await Self.counts(recorder).keys)
            #expect(keys.count == 1)
            #expect(keys.first?.gesture == Gesture.empty)
            #expect(keys.first?.action == .ringLaunch(bundleIdentifier: "com.apple.Safari"))
            #expect(keys.first?.site == nil)
        }
    }

    @Test("a failed merge is reported through onWriteError")
    func writeErrorForwarded() async {
        let timer = FakeFlushTimer()
        let recorder = Self.makeRecorder(store: FailingUsageStore(), timer: timer, context: ContextBox())
        var reported: [String] = []
        recorder.onWriteError = { error in reported.append(String(describing: error)) }

        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        await recorder.flushAndWait()
        // The report runs on the main actor after the write task finished; give it a chance to run.
        for _ in 0..<100 where reported.isEmpty {
            await Task.yield()
        }
        #expect(reported.count == 1)
    }

    @Test("deleteAll throws the store error")
    func deleteAllThrowsStoreError() async {
        let recorder = Self.makeRecorder(store: FailingUsageStore(), timer: FakeFlushTimer(), context: ContextBox())
        await #expect(throws: UsageFileError.malformed) {
            try await recorder.deleteAll()
        }
    }
}

@MainActor
@Suite("RememberingSiteSource")
struct RememberingSiteSourceTests {
    /// Site source double with settable values.
    @MainActor
    final class FakeSiteSource: ActiveSiteSource {
        var host: String?
        var page: ActivePage?
        private(set) var hostReads = 0

        func currentHost() -> String? {
            hostReads += 1
            return host
        }

        func currentPage() -> ActivePage? { page }
    }

    @Test("currentHost is forwarded and remembered")
    func remembersHostFromCurrentHost() {
        let fake = FakeSiteSource()
        fake.host = "github.com"
        let memory = RememberingSiteSource(wrapping: fake)
        #expect(memory.currentHost() == "github.com")
        #expect(memory.lastHost == "github.com")
    }

    @Test("currentPage is forwarded and only its host is remembered")
    func remembersHostFromCurrentPage() {
        let fake = FakeSiteSource()
        fake.page = ActivePage(host: "example.org", path: "/a/b")
        let memory = RememberingSiteSource(wrapping: fake)
        #expect(memory.currentPage() == ActivePage(host: "example.org", path: "/a/b"))
        #expect(memory.lastHost == "example.org")
    }

    @Test("forget clears the remembered host")
    func forgetClears() {
        let fake = FakeSiteSource()
        fake.host = "github.com"
        let memory = RememberingSiteSource(wrapping: fake)
        _ = memory.currentHost()
        memory.forget()
        #expect(memory.lastHost == nil)
    }

    @Test("a nil host from the source is remembered as nil")
    func nilHostRemembered() {
        let fake = FakeSiteSource()
        fake.host = "github.com"
        let memory = RememberingSiteSource(wrapping: fake)
        _ = memory.currentHost()
        fake.host = nil
        #expect(memory.currentHost() == nil)
        #expect(memory.lastHost == nil)
    }
}
