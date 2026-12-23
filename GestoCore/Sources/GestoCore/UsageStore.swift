/// Persists usage counters (issue #215). Calls run off the main actor, one after another:
/// `UsageRecorder` chains them, so an implementation never sees two calls at once.
public protocol UsageStore: Sendable {
    /// Adds the counts to the files of their years. A batch spanning several years is written year by year.
    /// If some counts cannot be written, the error is a `UsageWriteFailure` that names exactly those counts;
    /// the others are on disk.
    func merge(_ increments: [UsageKey: Int]) throws
    /// The counts of one year. An empty `UsageYear` if there is no file. Throws on a corrupt file.
    func load(year: Int) throws -> UsageYear
    /// The years that have a file, ascending.
    func years() throws -> [Int]
    /// The first day with a count across all years, `nil` if there is none. Corrupt files are skipped.
    func earliestDay() throws -> UsageDay?
    /// Removes every usage file and every moved-aside corrupt copy. Other files stay.
    func deleteAll() throws
    /// Removes the domains an earlier version counted from the stored years. Files without domains are not
    /// written, and a file that cannot be read or has a newer format stays as it is.
    func removeStoredSites() throws
}

extension UsageStore {
    /// For stores that never held domains.
    public func removeStoredSites() throws {}
}

/// One-shot timer on the main actor, same shape as `GestoMac`'s `OneShotTimer`, so the Mac
/// timer can conform without a wrapper.
@MainActor
public protocol UsageFlushTimer: AnyObject {
    /// Runs `action` once after `delay`. Replaces any pending action.
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void)
    /// Drops the pending action, if any.
    func cancel()
}
