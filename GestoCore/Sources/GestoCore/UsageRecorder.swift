import Foundation

/// Counts performed gestures in memory and writes them to a `UsageStore` in the background (issue #214, #215).
///
/// `record` runs inside the input hook: it does no I/O and no logging, only one dictionary increment.
/// The buffer is written after `flushDelay`, when the sleep notification fires, before any read, and
/// on termination. All store calls go through one chain of detached tasks, so writes, deletes and reads
/// run in the order they were requested and never overlap.
@MainActor
public final class UsageRecorder {
    /// Time after the first count of an empty buffer before the buffer is written (5 minutes).
    public static let flushDelay: Duration = .seconds(300)

    public private(set) var isEnabled: Bool
    /// Number of distinct keys waiting in the buffer.
    public var pendingKeyCount: Int { buffer.count }
    /// Called on the main actor after a failed merge. Carries the error only; never counts or keys.
    public var onWriteError: (@MainActor (any Error) -> Void)?

    private let store: any UsageStore
    private let timer: any UsageFlushTimer
    private let calendar: Calendar
    private let now: @MainActor () -> Date
    private let context: @MainActor () -> UsageContext
    private var buffer: [UsageKey: Int] = [:]
    /// End of the write chain: every new store call waits for it.
    private var tail: Task<Void, Never>?

    public init(
        store: any UsageStore,
        timer: any UsageFlushTimer,
        calendar: Calendar,
        now: @escaping @MainActor () -> Date,
        context: @escaping @MainActor () -> UsageContext,
        isEnabled: Bool
    ) {
        self.store = store
        self.timer = timer
        self.calendar = calendar
        self.now = now
        self.context = context
        self.isEnabled = isEnabled
    }

    /// Switching off drops the buffer and cancels the timer. Files stay.
    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if !enabled {
            buffer.removeAll()
            timer.cancel()
        }
    }

    /// Counts one performed action. Called from the input hook: no I/O.
    public func record(gesture: Gesture, action: BoundAction) {
        guard isEnabled else { return }
        let current = context()
        add(gesture: gesture, action: UsageAction(action), context: current)
    }

    /// Counts one app picked in the app ring. Its own counter, not a gesture (see `UsageAction.countsAsGesture`).
    public func recordRingLaunch(_ app: LauncherApp) {
        guard isEnabled else { return }
        let current = context()
        add(gesture: .empty, action: .ringLaunch(bundleIdentifier: app.bundleIdentifier), context: current)
    }

    /// Hands the buffer to the write chain and returns at once. Does nothing if the buffer is empty.
    public func flush() {
        guard !buffer.isEmpty else { return }
        let batch = buffer
        buffer.removeAll()
        timer.cancel()
        let store = self.store
        enqueueWrite { try store.merge(batch) }
    }

    /// Flushes and waits until every queued store call has finished.
    public func flushAndWait() async {
        flush()
        await tail?.value
    }

    /// Drops the buffer, then deletes all files after the pending writes. Store errors are thrown, not reported.
    public func deleteAll() async throws {
        buffer.removeAll()
        timer.cancel()
        let store = self.store
        try await enqueue { try store.deleteAll() }.value
    }

    /// Flushes, then runs `body` on the store after the pending writes and returns its result.
    public func read<T: Sendable>(_ body: @escaping @Sendable (any UsageStore) throws -> T) async throws -> T {
        flush()
        let store = self.store
        return try await enqueue { try body(store) }.value
    }

    // MARK: - Internals

    private func add(gesture: Gesture, action: UsageAction, context: UsageContext) {
        let day = UsageDay(date: now(), calendar: calendar)
        let key = UsageKey(
            day: day,
            gesture: gesture,
            action: action,
            bundleIdentifier: context.bundleIdentifier,
            site: Self.site(from: context.siteHost)
        )
        let wasEmpty = buffer.isEmpty
        let current = buffer[key, default: 0]
        guard current < Int.max else { return }
        buffer[key] = current + 1
        if wasEmpty {
            timer.schedule(after: Self.flushDelay) { [weak self] in
                self?.flush()
            }
        }
    }

    /// The normalized host, or `nil` for no host and for IP addresses.
    private static func site(from host: String?) -> String? {
        guard let host, let normalized = DisabledSites.normalized(host), !normalized.isIPAddress else { return nil }
        return normalized.host
    }

    /// Appends `work` to the chain. The task starts after the previous one has finished.
    private func enqueue<T: Sendable>(_ work: @escaping @Sendable () throws -> T) -> Task<T, any Error> {
        let previous = tail
        let task = Task.detached(priority: .utility) { () throws -> T in
            await previous?.value
            return try work()
        }
        tail = Task.detached(priority: .utility) {
            _ = await task.result
        }
        return task
    }

    /// Appends a write to the chain and reports its failure on the main actor.
    private func enqueueWrite(_ work: @escaping @Sendable () throws -> Void) {
        let task = enqueue(work)
        Task { @MainActor [weak self] in
            do {
                try await task.value
            } catch {
                self?.onWriteError?(error)
            }
        }
    }
}
