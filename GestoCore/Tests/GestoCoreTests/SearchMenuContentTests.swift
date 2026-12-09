import Testing
@testable import GestoCore

@Suite("SearchMenuContent")
struct SearchMenuContentTests {
    private let query = SearchQuery(selection: "swift")!

    // MARK: Content

    @Test func contentNilWithoutEnabledEntries() {
        let disabled = SearchMenuEntry.defaults.map { entry -> SearchMenuEntry in
            var copy = entry
            copy.isEnabled = false
            return copy
        }
        #expect(SearchMenuContent(entries: disabled, query: query) == nil)
    }

    @Test func contentKeepsOnlyEnabledEntries() {
        var entries = SearchMenuEntry.defaults
        entries[0].isEnabled = false
        let content = SearchMenuContent(entries: entries, query: query)
        #expect(content?.titles == ["DuckDuckGo", "Wikipedia", "YouTube", "Idealo", "Brave Search", "Spotlight", "Finder"])
    }
}
