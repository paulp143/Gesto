import GestoAgentProtocol
import GestoCore

/// Decodes the bytes of a PRIMARY selection read (issue #230).
public enum PrimarySelectionText {
    /// Most bytes the agent reads; the core cuts the query to 200 characters anyway.
    public static let maximumBytes = 8192
    /// How long the agent waits for the owner of the selection.
    public static let readTimeoutMilliseconds: UInt32 = 300

    /// Strict UTF-8. With `truncated`, a character that the byte limit cut in half at the end is dropped first.
    /// `nil` for invalid UTF-8 anywhere else: a damaged selection is not searched for.
    public static func text(from bytes: [UInt8], truncated: Bool) -> String? {
        var end = bytes.count
        if truncated {
            var continuationBytes = 0
            while continuationBytes < 4, end - 1 - continuationBytes >= 0 {
                let byte = bytes[end - 1 - continuationBytes]
                if byte & 0xC0 == 0x80 {
                    continuationBytes += 1
                    continue
                }
                let needed = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
                if needed > continuationBytes + 1 { end -= continuationBytes + 1 }
                break
            }
        }
        return String(validating: bytes[..<end], as: UTF8.self)
    }
}

/// What the user chose in the menu.
public enum SearchMenuChoice: Equatable, Sendable {
    /// A URL for the browser (http or https).
    case web(urlString: String)
    /// The text for the Files window.
    case files(text: String)
    /// A Files choice whose text is longer than the wire format allows (`AgentWireFormat.maximumQueryBytes`): it can
    /// never reach the daemon, so the menu shows a hint instead of sending it.
    case filesNotTypable
}

/// The state of one menu in the agent: the rows, the token of the read that belongs to it and the query (issue #230).
/// A pure value so the rules are testable without GTK. The text of the selection is never stored beyond `query`,
/// and `query` goes away with the menu (`close`, `choose`).
public struct SearchMenuSession: Sendable {
    /// Grows with every `begin` and `close`; a read that finishes with an older token is dropped.
    public private(set) var token: UInt64 = 0
    private var items: [SearchMenuItem] = []
    private var query: SearchQuery?

    public init() {}

    /// `true` once a usable selection was read for the current menu.
    public var isShowingQuery: Bool { query != nil }

    /// Starts a menu with `items`; returns the token the read must present.
    public mutating func begin(_ items: [SearchMenuItem]) -> UInt64 {
        token &+= 1
        self.items = items
        query = nil
        return token
    }

    /// The titles to show, or `nil` if nothing may be shown: the token is stale, there is no text, the text is not
    /// valid UTF-8 or only whitespace, or there are no rows.
    public mutating func selectionRead(token: UInt64, bytes: [UInt8]?, truncated: Bool) -> [String]? {
        guard token == self.token, let bytes, !items.isEmpty,
              let text = PrimarySelectionText.text(from: bytes, truncated: truncated),
              let query = SearchQuery(selection: text) else { return nil }
        self.query = query
        return items.map(\.title)
    }

    /// The choice for row `index`, or `nil` for an index out of range, a missing query or a template that no longer
    /// validates (fail closed). The menu is closed in every case, so a second call returns `nil`.
    public mutating func choose(index: Int) -> SearchMenuChoice? {
        let query = self.query
        let items = self.items
        close()
        guard let query, items.indices.contains(index) else { return nil }
        let item = items[index]
        switch item.kind {
        case .web(let template):
            guard let engine = SearchWebEngine(name: item.title, urlTemplate: template),
                  let urlString = engine.urlString(for: query) else { return nil }
            return .web(urlString: urlString)
        case .files:
            // Characters with many combining marks can exceed the byte limit within the character limit.
            guard query.text.utf8.count <= AgentWireFormat.maximumQueryBytes else { return .filesNotTypable }
            return .files(text: query.text)
        }
    }

    /// Drops rows and query and makes the token of a running read stale.
    public mutating func close() {
        items = []
        query = nil
        token &+= 1
    }
}
