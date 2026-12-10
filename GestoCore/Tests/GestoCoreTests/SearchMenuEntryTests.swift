import Foundation
import Testing
@testable import GestoCore

@Suite("SearchMenuEntry")
struct SearchMenuEntryTests {
    /// Builds a web entry without `#require` nesting; `nil` if the engine or the id is invalid.
    private func webEntry(id: String, name: String, template: String) -> SearchMenuEntry? {
        guard let engine = SearchWebEngine(name: name, urlTemplate: template) else { return nil }
        return SearchMenuEntry(id: id, target: .web(engine))
    }

    // MARK: Validation

    @Test func rejectsEmptyName() {
        #expect(SearchWebEngine.validated(name: "  ", urlTemplate: "https://a.example/?q=%s") == .failure(.emptyName))
    }

    @Test func rejectsNameLongerThan40() {
        let name = String(repeating: "n", count: 41)
        #expect(SearchWebEngine.validated(name: name, urlTemplate: "https://a.example/?q=%s") == .failure(.nameTooLong))
    }

    @Test func acceptsNameOf40() {
        let name = String(repeating: "n", count: 40)
        #expect((try? SearchWebEngine.validated(name: name, urlTemplate: "https://a.example/?q=%s").get()) != nil)
    }

    @Test func rejectsEmptyURL() {
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: " ") == .failure(.emptyURL))
    }

    @Test func rejectsURLLongerThan2048() {
        let template = "https://a.example/?q=%s" + String(repeating: "x", count: 2048)
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: template) == .failure(.urlTooLong))
    }

    @Test func rejectsMissingPlaceholder() {
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: "https://a.example/search") == .failure(.missingPlaceholder))
    }

    @Test func rejectsInvalidURL() {
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: "https:///?q=%s") == .failure(.invalidURL))
    }

    @Test func rejectsPlaceholderInHost() {
        // The query would become the host and be sent to a server the user did not choose.
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: "https://%s.example.com") == .failure(.invalidURL))
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: "https://user%s@example.com/?q=%s") == .failure(.invalidURL))
    }

    @Test func acceptsPlaceholderInPathAndQuery() {
        #expect((try? SearchWebEngine.validated(name: "A", urlTemplate: "https://example.com/%s?q=%s").get()) != nil)
    }

    @Test func rejectsUnsupportedScheme() {
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: "ftp://a.example/?q=%s") == .failure(.unsupportedScheme))
        #expect(SearchWebEngine.validated(name: "A", urlTemplate: "javascript://a.example/%s") == .failure(.unsupportedScheme))
    }

    @Test func trimsNameAndTemplate() {
        let engine = try? SearchWebEngine.validated(name: "  Test  ", urlTemplate: "  https://a.example/?q=%s \n").get()
        #expect(engine?.name == "Test")
        #expect(engine?.urlTemplate == "https://a.example/?q=%s")
    }

    @Test func initReturnsNilForInvalidInput() {
        #expect(SearchWebEngine(name: "", urlTemplate: "https://a.example/?q=%s") == nil)
        #expect(SearchWebEngine(name: "A", urlTemplate: "https://a.example/?q=%s") != nil)
    }

    // MARK: URL creation

    @Test func encodesReservedCharacters() throws {
        let engine = try #require(SearchWebEngine(name: "A", urlTemplate: "https://a.example/?q=%s"))
        let query = try #require(SearchQuery(selection: "a b&c#d+e/f"))
        #expect(engine.url(for: query)?.absoluteString == "https://a.example/?q=a%20b%26c%23d%2Be%2Ff")
    }

    @Test func encodesUmlauts() throws {
        let engine = try #require(SearchWebEngine(name: "A", urlTemplate: "https://a.example/?q=%s"))
        let query = try #require(SearchQuery(selection: "Müller"))
        #expect(engine.url(for: query)?.absoluteString == "https://a.example/?q=M%C3%BCller")
    }

    @Test func replacesEveryPlaceholder() throws {
        let engine = try #require(SearchWebEngine(name: "A", urlTemplate: "https://a.example/?q=%s&alt=%s"))
        let query = try #require(SearchQuery(selection: "x"))
        #expect(engine.url(for: query)?.absoluteString == "https://a.example/?q=x&alt=x")
    }

    @Test func urlStringMatchesURL() throws {
        let engine = try #require(SearchWebEngine(name: "Google", urlTemplate: "https://www.google.com/search?q=%s"))
        let query = try #require(SearchQuery(selection: "a b&c"))
        #expect(engine.urlString(for: query) == "https://www.google.com/search?q=a%20b%26c")
        #expect(engine.urlString(for: query) == engine.url(for: query)?.absoluteString)
    }

    @Test func urlStringPercentEncodesUnicode() throws {
        let engine = try #require(SearchWebEngine(name: "A", urlTemplate: "https://a.example/?q=%s"))
        let query = try #require(SearchQuery(selection: "Straße"))
        #expect(try #require(engine.urlString(for: query)).contains("Stra%C3%9Fe"))
    }

    // MARK: Entries

    @Test func defaultsOrderAndIDs() {
        #expect(SearchMenuEntry.defaults.map(\.id) == ["google", "duckduckgo", "wikipedia", "youtube", "idealo", "brave", "spotlight", "finder"])
        #expect(SearchMenuEntry.defaults.map(\.title) == ["Google", "DuckDuckGo", "Wikipedia", "YouTube", "Idealo", "Brave Search", "Spotlight", "Finder"])
    }

    @Test func defaultsAreEnabledAndFixedKindsAreMarked() {
        #expect(SearchMenuEntry.defaults.allSatisfy { $0.isEnabled })
        #expect(SearchMenuEntry.defaults.map(\.isFixed) == [false, false, false, false, false, false, true, true])
    }

    @Test func defaultWikipediaUsesGermanSite() {
        let wikipedia = SearchMenuEntry.defaults.first { $0.id == "wikipedia" }
        guard case .web(let engine)? = wikipedia?.target else {
            Issue.record("Wikipedia default is not a web entry")
            return
        }
        #expect(engine.urlTemplate == "https://de.wikipedia.org/w/index.php?search=%s")
    }

    @Test func initRejectsEmptyOrLongID() {
        #expect(SearchMenuEntry(id: "", target: .spotlight) == nil)
        #expect(SearchMenuEntry(id: String(repeating: "i", count: 65), target: .spotlight) == nil)
        #expect(SearchMenuEntry(id: String(repeating: "i", count: 64), target: .spotlight) != nil)
    }

    @Test func normalizedKeepsValidDefaults() {
        #expect(SearchMenuEntry.normalized(SearchMenuEntry.defaults) == SearchMenuEntry.defaults)
    }

    @Test func normalizedDropsDuplicateIDs() throws {
        let first = try #require(webEntry(id: "dup", name: "A", template: "https://a.example/?q=%s"))
        let second = try #require(webEntry(id: "dup", name: "B", template: "https://b.example/?q=%s"))
        let result = SearchMenuEntry.normalized([first, second] + SearchMenuEntry.defaults)
        #expect(result.filter { $0.id == "dup" }.map(\.title) == ["A"])
    }

    @Test func normalizedAppendsMissingFixedEntriesEnabled() throws {
        let web = try #require(webEntry(id: "g", name: "G", template: "https://g.example/?q=%s"))
        let result = SearchMenuEntry.normalized([web])
        #expect(result.map(\.id) == ["g", "spotlight", "finder"])
        #expect(result.suffix(2).allSatisfy { $0.isEnabled })
    }

    @Test func normalizedKeepsOneSpotlightAndOneFinder() throws {
        let spotlightOff = try #require(SearchMenuEntry(id: "spotlight", target: .spotlight, isEnabled: false))
        let extraSpotlight = try #require(SearchMenuEntry(id: "other", target: .spotlight))
        let result = SearchMenuEntry.normalized([spotlightOff, extraSpotlight])
        #expect(result.filter { $0.target == .spotlight }.count == 1)
        #expect(result.first { $0.isFixed && $0.title == "Spotlight" }?.isEnabled == false)
        #expect(result.filter { $0.target == .finder }.count == 1)
    }

    @Test func normalizedGivesFixedEntriesTheirCanonicalIDs() throws {
        let renamed = try #require(SearchMenuEntry(id: "other", target: .finder))
        let result = SearchMenuEntry.normalized([renamed])
        #expect(result.map(\.id) == ["finder", "spotlight"])
    }

    @Test func normalizedDropsWebEntriesWithReservedIDs() throws {
        let impostor = try #require(webEntry(id: "spotlight", name: "X", template: "https://x.example/?q=%s"))
        let result = SearchMenuEntry.normalized([impostor])
        #expect(result.map(\.id) == ["spotlight", "finder"])
        #expect(result.allSatisfy { $0.isFixed })
    }

    @Test func normalizedCapsWebEntriesAt14() throws {
        let web = try (0..<20).map { index in
            try #require(webEntry(id: "w\(index)", name: "W\(index)", template: "https://w.example/?q=%s"))
        }
        let result = SearchMenuEntry.normalized(web)
        #expect(result.count == SearchMenuEntry.maximumCount)
        #expect(result.filter { !$0.isFixed }.count == SearchMenuEntry.maximumCount - 2)
        #expect(result.suffix(2).map(\.id) == ["spotlight", "finder"])
    }
}
