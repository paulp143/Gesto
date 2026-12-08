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

/// Store double that records the order of the calls, the most calls that ran at once and the counts it
/// accepted. The first `failFirstMerges` merges fail. `@unchecked Sendable` because every access to the
/// mutable state goes through `lock`; the recorder calls the store from detached tasks, so a plain
/// class could not be Sendable.
private final class OrderRecordingStore: UsageStore, @unchecked Sendable {
    private let lock = NSLock()
    private let mergeDuration: TimeInterval
    private var failuresLeft: Int
    private var calls: [String] = []
    private var running = 0
    private var maximumRunning = 0
    private var mergedTotal = 0

    init(mergeDuration: TimeInterval, failFirstMerges: Int = 0) {
        self.mergeDuration = mergeDuration
        self.failuresLeft = failFirstMerges
    }

    var snapshot: (calls: [String], maximumRunning: Int, mergedTotal: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (calls, maximumRunning, mergedTotal)
    }

    private func begin(_ name: String) {
        lock.lock()
        calls.append(name)
        running += 1
        maximumRunning = max(maximumRunning, running)
        lock.unlock()
    }

    private func end() {
        lock.lock()
        running -= 1
        lock.unlock()
    }

    func merge(_ increments: [UsageKey: Int]) throws {
        begin("merge")
        defer { end() }
        Thread.sleep(forTimeInterval: mergeDuration)
        lock.lock()
        defer { lock.unlock() }
        if failuresLeft > 0 {
            failuresLeft -= 1
            throw UsageFileError.malformed
        }
        mergedTotal += increments.values.reduce(0, +)
    }

    func load(year: Int) throws -> UsageYear {
        begin("load")
        defer { end() }
        return UsageYear(year: year)
    }

    func years() throws -> [Int] {
        begin("years")
        defer { end() }
        return []
    }

    func earliestDay() throws -> UsageDay? {
        begin("earliestDay")
        defer { end() }
        return nil
    }

    func deleteAll() throws {
        begin("deleteAll")
        end()
    }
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

    /// A clock the test can move.
    private final class NowBox {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    private static func makeRecorder(
        store: any UsageStore,
        timer: FakeFlushTimer,
        context: ContextBox,
        isEnabled: Bool = true,
        calendar: Calendar? = nil,
        now: NowBox? = nil
    ) -> UsageRecorder {
        UsageRecorder(
            store: store,
            timer: timer,
            calendar: calendar ?? berlinCalendar(),
            now: { now?.date ?? fixedNow },
            context: { context.context },
            isEnabled: isEnabled
        )
    }

    /// Lets the main actor run the tasks that report a failed write and take its counts back.
    private static func settle(until condition: () -> Bool) async {
        for _ in 0..<2000 where !condition() {
            await Task.yield()
        }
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
        // The report runs on the main actor after the write task finished; give it a chance to run, then give a
        // wrongly repeated report a chance to show up too.
        await Self.settle { !reported.isEmpty }
        for _ in 0..<50 {
            await Task.yield()
        }
        #expect(reported == ["malformed"])
    }

    @Test("the timer firing writes the buffer and the next count arms it again")
    func timerFireWritesBufferAndRearms() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            #expect(timer.isArmed)

            timer.fire()
            #expect(recorder.pendingKeyCount == 0)
            await recorder.flushAndWait()
            // The file is read directly, so only the timer can explain the data.
            let loaded = try DirectoryUsageStore(directory: root).load(year: 2027)
            #expect(loaded.counts.values.reduce(0, +) == 1)

            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            #expect(timer.scheduleCount == 2)
        }
    }

    @Test("a timer that fires after the recorder is gone does nothing")
    func firingAfterRecorderIsGoneIsNoOp() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            var recorder: UsageRecorder? = Self.makeRecorder(
                store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox()
            )
            recorder?.record(gesture: Gesture(.left), action: .builtIn(.back))
            recorder = nil
            timer.fire()
            #expect(!FileManager.default.fileExists(atPath: root.path))
        }
    }

    @Test("deleting drops counts that were never written, and the pending timer")
    func deleteAllDropsUnflushedBufferAndTimer() async throws {
        try await Self.withTemporaryDirectory { root in
            let timer = FakeFlushTimer()
            let store = DirectoryUsageStore(directory: root)
            let recorder = Self.makeRecorder(store: store, timer: timer, context: ContextBox())
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            #expect(timer.isArmed)

            try await recorder.deleteAll()
            #expect(recorder.pendingKeyCount == 0)
            #expect(!timer.isArmed)
            timer.fire()
            await recorder.flushAndWait()
            let checked1 = try store.years()
            #expect(checked1 == [])
        }
    }

    @Test("store calls run in the order they were requested and never overlap")
    func storeCallsRunInRequestOrderAndNeverOverlap() async throws {
        let store = OrderRecordingStore(mergeDuration: 0.05)
        let recorder = Self.makeRecorder(store: store, timer: FakeFlushTimer(), context: ContextBox())
        // Three flushes are queued while the first merge is still running.
        for direction in [Direction.left, .right, .up] {
            recorder.record(gesture: Gesture(direction), action: .builtIn(.back))
            recorder.flush()
        }
        _ = try await recorder.read { try $0.years() }
        try await recorder.deleteAll()
        recorder.record(gesture: Gesture(.down), action: .builtIn(.back))
        await recorder.flushAndWait()

        let result = store.snapshot
        #expect(result.calls == ["merge", "merge", "merge", "years", "deleteAll", "merge"])
        #expect(result.maximumRunning == 1)
        #expect(result.mergedTotal == 4)
    }

    @Test("flushing twice writes once, and a disabled recorder writes nothing")
    func flushIsIdempotentAndNeedsEnabled() async {
        let store = OrderRecordingStore(mergeDuration: 0)
        let recorder = Self.makeRecorder(store: store, timer: FakeFlushTimer(), context: ContextBox())
        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        recorder.flush()
        recorder.flush()
        await recorder.flushAndWait()
        #expect(store.snapshot.calls == ["merge"])

        recorder.setEnabled(false)
        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        recorder.flush()
        await recorder.flushAndWait()
        #expect(store.snapshot.calls == ["merge"])
    }

    @Test("switching on again counts again, and setting the same value changes nothing")
    func reEnablingCountsAgain() {
        let timer = FakeFlushTimer()
        let recorder = Self.makeRecorder(store: FailingUsageStore(), timer: timer, context: ContextBox())
        recorder.setEnabled(true)
        #expect(timer.cancelCount == 0)

        recorder.setEnabled(false)
        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        #expect(recorder.pendingKeyCount == 0)

        recorder.setEnabled(true)
        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        #expect(recorder.pendingKeyCount == 1)
    }

    @Test("a disabled recorder ignores ring launches too")
    func disabledRingLaunchRecordsNothing() throws {
        let recorder = Self.makeRecorder(store: FailingUsageStore(), timer: FakeFlushTimer(), context: ContextBox(), isEnabled: false)
        recorder.recordRingLaunch(try #require(LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")))
        #expect(recorder.pendingKeyCount == 0)
    }

    @Test("after a failed write the counts are kept and written by the next flush")
    func failedWriteKeepsCountsForTheNextFlush() async {
        let store = OrderRecordingStore(mergeDuration: 0, failFirstMerges: 1)
        let timer = FakeFlushTimer()
        let recorder = Self.makeRecorder(store: store, timer: timer, context: ContextBox())
        var reported = 0
        recorder.onWriteError = { _ in reported += 1 }

        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        await recorder.flushAndWait()
        await Self.settle { recorder.pendingKeyCount == 1 }
        #expect(reported == 1)
        #expect(recorder.pendingKeyCount == 1)
        #expect(timer.isArmed)

        timer.fire()
        await recorder.flushAndWait()
        #expect(store.snapshot.mergedTotal == 1)
        #expect(reported == 1)
    }

    @Test("a store that keeps failing cannot grow the buffer beyond the limit")
    func restoredBufferIsCapped() async {
        let context = ContextBox()
        let recorder = Self.makeRecorder(store: FailingUsageStore(), timer: FakeFlushTimer(), context: context)
        let limit = UsageRecorder.maximumPendingKeys
        for index in 0..<(limit + 100) {
            context.context = UsageContext(bundleIdentifier: "com.example.app\(index)", siteHost: nil)
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        }
        await recorder.flushAndWait()
        await Self.settle { recorder.pendingKeyCount > 0 }
        #expect(recorder.pendingKeyCount == limit)
    }

    @Test("a failure that is reported after switching off or deleting brings no counts back")
    func lateFailureDoesNotResurrectCounts() async throws {
        let store = OrderRecordingStore(mergeDuration: 0.2, failFirstMerges: 2)
        let recorder = Self.makeRecorder(store: store, timer: FakeFlushTimer(), context: ContextBox())
        var reported = 0
        recorder.onWriteError = { _ in reported += 1 }

        recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
        recorder.flush()
        recorder.setEnabled(false)
        await recorder.flushAndWait()
        await Self.settle { reported == 1 }
        #expect(recorder.pendingKeyCount == 0)

        recorder.setEnabled(true)
        recorder.record(gesture: Gesture(.right), action: .builtIn(.forward))
        recorder.flush()
        try await recorder.deleteAll()
        await Self.settle { reported == 2 }
        #expect(recorder.pendingKeyCount == 0)
    }

    @Test("only the years that failed come back, and the written year is not counted twice")
    func onlyFailedYearsComeBack() async throws {
        try await Self.withTemporaryDirectory { root in
            // A folder where the 2027 file should be makes that year fail.
            let blocker = root.appendingPathComponent("usage-2027.json")
            try FileManager.default.createDirectory(at: blocker, withIntermediateDirectories: true)
            let timer = FakeFlushTimer()
            let now = NowBox(ISO8601DateFormatter().date(from: "2026-12-31T12:00:00Z")!)
            let recorder = Self.makeRecorder(
                store: DirectoryUsageStore(directory: root), timer: timer, context: ContextBox(), now: now
            )
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            now.date = ISO8601DateFormatter().date(from: "2027-01-01T12:00:00Z")!
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))

            await recorder.flushAndWait()
            await Self.settle { recorder.pendingKeyCount > 0 }
            #expect(recorder.pendingKeyCount == 1)
            let checked2 = try DirectoryUsageStore(directory: root).load(year: 2026).counts.values.reduce(0, +)
            #expect(checked2 == 1)

            try FileManager.default.removeItem(at: blocker)
            timer.fire()
            await recorder.flushAndWait()
            let store = DirectoryUsageStore(directory: root)
            let checked3 = try store.load(year: 2027).counts.values.reduce(0, +)
            #expect(checked3 == 1)
            let checked4 = try store.load(year: 2026).counts.values.reduce(0, +)
            #expect(checked4 == 1)
        }
    }

    @Test("a count right before and right after local midnight lands in two year files")
    func recordsAcrossLocalMidnightIntoTwoYearFiles() async throws {
        try await Self.withTemporaryDirectory { root in
            let now = NowBox(ISO8601DateFormatter().date(from: "2027-12-31T22:59:00Z")!)
            let recorder = Self.makeRecorder(
                store: DirectoryUsageStore(directory: root), timer: FakeFlushTimer(), context: ContextBox(), now: now
            )
            // 23:59 on New Year's Eve in Berlin, then 00:01 on January 1.
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            now.date = ISO8601DateFormatter().date(from: "2027-12-31T23:01:00Z")!
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            await recorder.flushAndWait()

            let store = DirectoryUsageStore(directory: root)
            let checked5 = try store.load(year: 2027).counts.keys.map(\.day)
            #expect(checked5 == [UsageDay(year: 2027, month: 12, day: 31)!])
            let checked6 = try store.load(year: 2028).counts.keys.map(\.day)
            #expect(checked6 == [UsageDay(year: 2028, month: 1, day: 1)!])
        }
    }

    @Test("a clock before 1970 is counted on the first storable day")
    func clockBeforeTheEpochIsCountedOnTheEpochDay() async throws {
        try await Self.withTemporaryDirectory { root in
            var losAngeles = Calendar(identifier: .gregorian)
            losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
            let recorder = Self.makeRecorder(
                store: DirectoryUsageStore(directory: root), timer: FakeFlushTimer(), context: ContextBox(),
                calendar: losAngeles, now: NowBox(Date(timeIntervalSince1970: 0))
            )
            recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            await recorder.flushAndWait()

            let store = DirectoryUsageStore(directory: root)
            let checked7 = try store.years()
            #expect(checked7 == [1970])
            let checked8 = try store.load(year: 1970).counts.keys.map(\.day)
            #expect(checked8 == [UsageDay.epoch])
        }
    }

    @Test("sites are normalized to literal values and an address is dropped")
    func siteIsNormalizedToLiteralValues() async throws {
        try await Self.withTemporaryDirectory { root in
            let context = ContextBox()
            let recorder = Self.makeRecorder(store: DirectoryUsageStore(directory: root), timer: FakeFlushTimer(), context: context)
            let cases: [(host: String?, site: String?)] = [
                ("github.com", "github.com"), ("GITHUB.COM", "github.com"), ("192.168.0.1", nil), ("::1", nil), ("", nil), (nil, nil),
            ]
            for (index, entry) in cases.enumerated() {
                context.context = UsageContext(bundleIdentifier: "com.example.app\(index)", siteHost: entry.host)
                recorder.record(gesture: Gesture(.left), action: .builtIn(.back))
            }

            let counts = try await Self.counts(recorder)
            for (index, entry) in cases.enumerated() {
                let key = counts.keys.first { $0.bundleIdentifier == "com.example.app\(index)" }
                #expect(key != nil)
                #expect(key?.site == entry.site, "host \(entry.host ?? "nil")")
            }
        }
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

    @Test("the host is remembered only when the block list gives the gate a reason to read it")
    func hostIsRememberedOnlyWhenTheGateReads() {
        let fake = FakeSiteSource()
        fake.host = "github.com"
        let memory = RememberingSiteSource(wrapping: fake)

        // Nothing is blocked: the gate never reads the source, so no host is remembered and no read happens.
        _ = ActiveSiteGate.gesturesAllowed(source: memory, disabledSites: [], disabledLinks: .none)
        #expect(memory.lastHost == nil)
        #expect(fake.hostReads == 0)

        // A blocked site makes the gate read the page the gesture is used on, and the statistics reuse that read.
        _ = ActiveSiteGate.gesturesAllowed(source: memory, disabledSites: ["example.org"], disabledLinks: .none)
        #expect(memory.lastHost == "github.com")
        #expect(fake.hostReads == 1)
    }

    @Test("a second press forgets the host of the first")
    func secondPressForgetsHostOfFirst() {
        let fake = FakeSiteSource()
        fake.host = "github.com"
        let memory = RememberingSiteSource(wrapping: fake)
        _ = ActiveSiteGate.gesturesAllowed(source: memory, disabledSites: ["example.org"], disabledLinks: .none)
        #expect(memory.lastHost == "github.com")

        // The next press clears the memory, and the page can no longer be read.
        memory.forget()
        fake.host = nil
        _ = ActiveSiteGate.gesturesAllowed(source: memory, disabledSites: ["example.org"], disabledLinks: .none)
        #expect(memory.lastHost == nil)
    }

    @Test("a blocked link makes the gate read the page, and only its host is remembered")
    func linkRuleRemembersOnlyTheHost() throws {
        let fake = FakeSiteSource()
        fake.page = ActivePage(host: "youtube.com", path: "/watch?v=abc")
        let memory = RememberingSiteSource(wrapping: fake)
        let links = BlockedLinks([try #require(BlockedSite(host: "example.org", path: "/x"))])
        _ = ActiveSiteGate.gesturesAllowed(source: memory, disabledSites: [], disabledLinks: links)
        #expect(memory.lastHost == "youtube.com")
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
