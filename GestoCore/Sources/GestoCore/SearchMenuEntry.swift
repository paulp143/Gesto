import Foundation

/// Why a web search entry was refused (issue #229).
public enum SearchEngineInputError: Error, Sendable, Equatable {
    case emptyName
    case nameTooLong
    case emptyURL
    case urlTooLong
    case missingPlaceholder
    case invalidURL
    case unsupportedScheme
}

/// A web search: a name and a URL template that contains the placeholder `%s` (issue #229).
public struct SearchWebEngine: Sendable, Hashable {
    /// Replaced by the percent-encoded query.
    public static let placeholder = "%s"
    public static let maximumNameLength = 40
    public static let maximumURLLength = 2048

    public let name: String
    public let urlTemplate: String

    private init(validatedName name: String, validatedTemplate urlTemplate: String) {
        self.name = name
        self.urlTemplate = urlTemplate
    }

    /// Trims both values, then checks them in this order: name empty, name too long, URL empty,
    /// URL too long, placeholder missing, URL invalid, scheme not http or https.
    public static func validated(name: String, urlTemplate: String) -> Result<SearchWebEngine, SearchEngineInputError> {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTemplate = urlTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty { return .failure(.emptyName) }
        if trimmedName.count > maximumNameLength { return .failure(.nameTooLong) }
        if trimmedTemplate.isEmpty { return .failure(.emptyURL) }
        if trimmedTemplate.count > maximumURLLength { return .failure(.urlTooLong) }
        if !trimmedTemplate.contains(placeholder) { return .failure(.missingPlaceholder) }
        let probe = trimmedTemplate.replacingOccurrences(of: placeholder, with: "test")
        guard let components = URLComponents(string: probe),
              URL(string: probe) != nil,
              let scheme = components.scheme?.lowercased(),
              let host = components.host, !host.isEmpty else {
            return .failure(.invalidURL)
        }
        guard scheme == "http" || scheme == "https" else { return .failure(.unsupportedScheme) }
        // The query must never end up in the host, where it would be sent to a server the user did not choose.
        if let separator = trimmedTemplate.range(of: "://") {
            let afterScheme = trimmedTemplate[separator.upperBound...]
            let authority = afterScheme.prefix { !"/?#".contains($0) }
            if authority.contains(placeholder) { return .failure(.invalidURL) }
        }
        return .success(SearchWebEngine(validatedName: trimmedName, validatedTemplate: trimmedTemplate))
    }

    /// `nil` when `validated` refuses the input.
    public init?(name: String, urlTemplate: String) {
        guard case .success(let engine) = Self.validated(name: name, urlTemplate: urlTemplate) else { return nil }
        self = engine
    }

    /// The template with every placeholder replaced by the query, percent-encoded against the
    /// RFC 3986 unreserved set (A-Z a-z 0-9 - . _ ~). `nil` only if the result is not a valid URL.
    public func url(for query: SearchQuery) -> URL? {
        guard let encoded = query.text.addingPercentEncoding(withAllowedCharacters: Self.unreserved) else { return nil }
        return URL(string: urlTemplate.replacingOccurrences(of: Self.placeholder, with: encoded))
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
}

extension SearchWebEngine {
    /// `url(for:)` as a string, for callers that do not import Foundation (GestoLinuxKit, issue #230).
    /// `nil` exactly when `url(for:)` is `nil`.
    public func urlString(for query: SearchQuery) -> String? {
        url(for: query)?.absoluteString
    }
}

/// What a search menu entry opens.
public enum SearchMenuTarget: Sendable, Hashable {
    case web(SearchWebEngine)
    /// Spotlight: the query is typed into its search field by the platform layer.
    case spotlight
    /// The Finder search window: the query is typed into its search field by the platform layer.
    /// On Linux the platform layer shows it as „Dateien" (Nautilus); Spotlight is hidden there (#230).
    case finder
}

/// One row of the search menu (issue #229). Spotlight and Finder are fixed: they can be toggled
/// and reordered, but not edited or removed.
public struct SearchMenuEntry: Sendable, Hashable, Identifiable {
    public static let maximumIDLength = 64
    /// Most entries a list holds, Spotlight and Finder included.
    public static let maximumCount = 16

    public let id: String
    public var target: SearchMenuTarget
    public var isEnabled: Bool

    /// `nil` for an empty id or one longer than `maximumIDLength` characters.
    public init?(id: String, target: SearchMenuTarget, isEnabled: Bool = true) {
        guard !id.isEmpty, id.count <= Self.maximumIDLength else { return nil }
        self.id = id
        self.target = target
        self.isEnabled = isEnabled
    }

    /// The entry's name: the engine name for web entries, "Spotlight" or "Finder" for the fixed kinds.
    /// Proper names, not localized.
    public var title: String {
        switch target {
        case .web(let engine): engine.name
        case .spotlight: "Spotlight"
        case .finder: "Finder"
        }
    }

    /// `true` for Spotlight and Finder.
    public var isFixed: Bool {
        switch target {
        case .web: false
        case .spotlight, .finder: true
        }
    }

    /// Default list: Google, DuckDuckGo, Wikipedia (German), YouTube, Idealo (price comparison), Brave Search, Spotlight, Finder. All enabled.
    public static let defaults: [SearchMenuEntry] = [
        webDefault(id: "google", name: "Google", template: "https://www.google.com/search?q=%s"),
        webDefault(id: "duckduckgo", name: "DuckDuckGo", template: "https://duckduckgo.com/?q=%s"),
        webDefault(id: "wikipedia", name: "Wikipedia", template: "https://de.wikipedia.org/w/index.php?search=%s"),
        webDefault(id: "youtube", name: "YouTube", template: "https://www.youtube.com/results?search_query=%s"),
        webDefault(id: "idealo", name: "Idealo", template: "https://www.idealo.de/preisvergleich/MainSearchProductCategory.html?q=%s"),
        webDefault(id: "brave", name: "Brave Search", template: "https://search.brave.com/search?q=%s"),
        SearchMenuEntry(id: "spotlight", target: .spotlight),
        SearchMenuEntry(id: "finder", target: .finder),
    ].compactMap { $0 }

    /// Returns a valid list. Rules, in order:
    /// 1. The first entry per id wins; later duplicates are dropped.
    /// 2. Exactly one Spotlight and one Finder entry remain. Extra ones are dropped. Missing ones
    ///    are appended enabled, Spotlight before Finder.
    /// 3. Web entries beyond `maximumCount - 2` are dropped. Fixed entries are always kept.
    public static func normalized(_ entries: [SearchMenuEntry]) -> [SearchMenuEntry] {
        let reservedIDs: Set<String> = ["spotlight", "finder"]
        var seenIDs: Set<String> = []
        var hasSpotlight = false
        var hasFinder = false
        var webCount = 0
        var result: [SearchMenuEntry] = []
        for entry in entries {
            switch entry.target {
            case .web:
                // Web ids must not take the ids of the fixed entries.
                guard !reservedIDs.contains(entry.id), !seenIDs.contains(entry.id), webCount < maximumCount - 2 else { continue }
                webCount += 1
                seenIDs.insert(entry.id)
                result.append(entry)
            case .spotlight:
                guard !hasSpotlight else { continue }
                hasSpotlight = true
                // Fixed entries always carry their canonical id, whatever id the input had.
                result.append(SearchMenuEntry(id: "spotlight", target: .spotlight, isEnabled: entry.isEnabled) ?? entry)
            case .finder:
                guard !hasFinder else { continue }
                hasFinder = true
                result.append(SearchMenuEntry(id: "finder", target: .finder, isEnabled: entry.isEnabled) ?? entry)
            }
        }
        if !hasSpotlight, let spotlight = SearchMenuEntry(id: "spotlight", target: .spotlight) {
            result.append(spotlight)
        }
        if !hasFinder, let finder = SearchMenuEntry(id: "finder", target: .finder) {
            result.append(finder)
        }
        return result
    }

    private static func webDefault(id: String, name: String, template: String) -> SearchMenuEntry? {
        guard let engine = SearchWebEngine(name: name, urlTemplate: template) else { return nil }
        return SearchMenuEntry(id: id, target: .web(engine))
    }
}
