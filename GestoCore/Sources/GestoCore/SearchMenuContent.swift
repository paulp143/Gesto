/// What the search menu shows: the enabled entries and the query they search for (issue #229).
/// The query exists only while the menu is open; the tracker drops it on every close.
public struct SearchMenuContent: Sendable, Equatable {
    /// Enabled entries in list order, at most `SearchMenuEntry.maximumCount`.
    public let entries: [SearchMenuEntry]
    public let query: SearchQuery

    /// `nil` if no entry is enabled.
    public init?(entries: [SearchMenuEntry], query: SearchQuery) {
        let enabled = Array(entries.filter(\.isEnabled).prefix(SearchMenuEntry.maximumCount))
        guard !enabled.isEmpty else { return nil }
        self.entries = enabled
        self.query = query
    }

    public var titles: [String] { entries.map(\.title) }
}

/// The entry the user clicked, with the query to search for.
public struct SearchMenuSelection: Sendable, Equatable {
    public let entry: SearchMenuEntry
    public let query: SearchQuery

    public init(entry: SearchMenuEntry, query: SearchQuery) {
        self.entry = entry
        self.query = query
    }
}
