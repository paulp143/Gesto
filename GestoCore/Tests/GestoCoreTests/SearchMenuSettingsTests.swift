import Foundation
import Testing
@testable import GestoCore

@Suite("SearchMenuSettings")
struct SearchMenuSettingsTests {
    private func decode(_ json: String) throws -> GestoSettings {
        try JSONDecoder().decode(GestoSettings.self, from: Data(json.utf8))
    }

    private func encodedJSON(_ settings: GestoSettings) throws -> String {
        String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
    }

    // MARK: Storage

    @Test func defaultsAreNotEncoded() throws {
        #expect(try !encodedJSON(GestoSettings()).contains("searchMenuEntries"))
    }

    @Test func changedListIsEncodedAndRoundTrips() throws {
        var settings = GestoSettings()
        settings.setSearchMenuEntry(id: "google", enabled: false)
        let json = try encodedJSON(settings)
        #expect(json.contains("\"searchMenuEntries\""))
        let decoded = try decode(json)
        #expect(decoded.searchMenuEntries == settings.searchMenuEntries)
        #expect(decoded.searchMenuEntries.first { $0.id == "google" }?.isEnabled == false)
    }

    @Test func missingKeyGivesDefaults() throws {
        #expect(try decode("{}").searchMenuEntries == SearchMenuEntry.defaults)
    }

    @Test func nullGivesDefaults() throws {
        #expect(try decode(#"{"searchMenuEntries":null}"#).searchMenuEntries == SearchMenuEntry.defaults)
    }

    @Test func nonArrayGivesDefaults() throws {
        #expect(try decode(#"{"searchMenuEntries":"nope"}"#).searchMenuEntries == SearchMenuEntry.defaults)
    }

    @Test func brokenElementsAreSkipped() throws {
        let json = #"{"searchMenuEntries":[42,{"id":"x"},{"id":"g","kind":"web","name":"G","url":"https://g.example/?q=%s","enabled":false}]}"#
        let entries = try decode(json).searchMenuEntries
        #expect(entries.first { $0.id == "g" }?.isEnabled == false)
        #expect(entries.count == 3) // "g" plus the fixed entries that normalization appends
    }

    @Test func unknownKindIsSkipped() throws {
        let json = #"{"searchMenuEntries":[{"id":"z","kind":"telepathy","enabled":true}]}"#
        #expect(try decode(json).searchMenuEntries.map(\.id) == ["spotlight", "finder"])
    }

    @Test func webEntryWithInvalidURLIsSkipped() throws {
        let json = #"{"searchMenuEntries":[{"id":"bad","kind":"web","name":"Bad","url":"ftp://x.example/%s","enabled":true}]}"#
        #expect(try !decode(json).searchMenuEntries.contains { $0.id == "bad" })
    }

    @Test func emptyArrayKeepsOnlyFixedEntries() throws {
        #expect(try decode(#"{"searchMenuEntries":[]}"#).searchMenuEntries.map(\.id) == ["spotlight", "finder"])
    }

    // MARK: Enabled entries

    @Test func enabledEntriesFiltersOffEntries() throws {
        var settings = GestoSettings()
        settings.setSearchMenuEntry(id: "youtube", enabled: false)
        #expect(!settings.enabledSearchMenuEntries.contains { $0.id == "youtube" })
        #expect(settings.enabledSearchMenuEntries.count == SearchMenuEntry.defaults.count - 1)
    }

    @Test func setUnknownIDChangesNothing() {
        var settings = GestoSettings()
        let before = settings.searchMenuEntries
        settings.setSearchMenuEntry(id: "nope", enabled: false)
        #expect(settings.searchMenuEntries == before)
    }

    // MARK: Adding

    @Test func addInsertsBeforeFixedEntries() {
        var settings = GestoSettings()
        let change1 = settings.addSearchWebEntry(name: "Bing", urlTemplate: "https://www.bing.com/search?q=%s", id: "bing")
        #expect(change1 == .done)
        #expect(settings.searchMenuEntries.map(\.id) == ["google", "duckduckgo", "wikipedia", "youtube", "idealo", "brave", "bing", "spotlight", "finder"])
        #expect(settings.searchMenuEntries.first { $0.id == "bing" }?.isEnabled == true)
    }

    @Test func addRejectsInvalidInput() {
        var settings = GestoSettings()
        let before = settings.searchMenuEntries
        let change2 = settings.addSearchWebEntry(name: "", urlTemplate: "https://a.example/?q=%s", id: "a")
        #expect(change2 == .rejected(.emptyName))
        let change3 = settings.addSearchWebEntry(name: "A", urlTemplate: "https://a.example/", id: "a")
        #expect(change3 == .rejected(.missingPlaceholder))
        #expect(settings.searchMenuEntries == before)
    }

    @Test func addRefusesFullList() {
        var settings = GestoSettings()
        // Defaults hold 8 entries; 8 web entries fill the list to 16.
        for index in 0..<8 {
            _ = settings.addSearchWebEntry(name: "W\(index)", urlTemplate: "https://w\(index).example/?q=%s", id: "w\(index)")
        }
        #expect(settings.searchMenuEntries.count == SearchMenuEntry.maximumCount)
        let change4 = settings.addSearchWebEntry(name: "Extra", urlTemplate: "https://e.example/?q=%s", id: "extra")
        #expect(change4 == .listFull)
    }

    @Test func addRefusesDuplicateOrUnusableID() {
        var settings = GestoSettings()
        let change5 = settings.addSearchWebEntry(name: "G", urlTemplate: "https://g.example/?q=%s", id: "google")
        #expect(change5 == .notFound)
        let change6 = settings.addSearchWebEntry(name: "G", urlTemplate: "https://g.example/?q=%s", id: "")
        #expect(change6 == .notFound)
    }

    // MARK: Editing

    @Test func updateChangesWebEntryAndKeepsPlaceAndState() {
        var settings = GestoSettings()
        settings.setSearchMenuEntry(id: "google", enabled: false)
        let change7 = settings.updateSearchWebEntry(id: "google", name: "Suche", urlTemplate: "https://s.example/?q=%s")
        #expect(change7 == .done)
        let entry = settings.searchMenuEntries.first
        #expect(entry?.id == "google")
        #expect(entry?.title == "Suche")
        #expect(entry?.isEnabled == false)
    }

    @Test func updateRejectsInvalidInput() {
        var settings = GestoSettings()
        let change8 = settings.updateSearchWebEntry(id: "google", name: "G", urlTemplate: "https://g.example/")
        #expect(change8 == .rejected(.missingPlaceholder))
        #expect(settings.searchMenuEntries.first?.title == "Google")
    }

    @Test func updateFixedOrUnknownIsNotFound() {
        var settings = GestoSettings()
        let change9 = settings.updateSearchWebEntry(id: "spotlight", name: "X", urlTemplate: "https://x.example/?q=%s")
        #expect(change9 == .notFound)
        let change10 = settings.updateSearchWebEntry(id: "nope", name: "X", urlTemplate: "https://x.example/?q=%s")
        #expect(change10 == .notFound)
    }

    // MARK: Removing

    @Test func removeWebEntry() {
        var settings = GestoSettings()
        let removed11 = settings.removeSearchMenuEntry(id: "youtube")
        #expect(removed11)
        #expect(!settings.searchMenuEntries.contains { $0.id == "youtube" })
    }

    @Test func removeFixedOrUnknownIsRefused() {
        var settings = GestoSettings()
        let before = settings.searchMenuEntries
        let removed12 = settings.removeSearchMenuEntry(id: "spotlight")
        #expect(!removed12)
        let removed13 = settings.removeSearchMenuEntry(id: "finder")
        #expect(!removed13)
        let removed14 = settings.removeSearchMenuEntry(id: "nope")
        #expect(!removed14)
        #expect(settings.searchMenuEntries == before)
    }

    // MARK: Moving

    @Test func moveByIndexSetFollowsOnMoveGaps() {
        // Default order: google, duckduckgo, wikipedia, youtube, idealo, brave, spotlight, finder.
        // The gap is the position before which the moved entries land (SwiftUI onMove semantics).
        let cases: [(IndexSet, Int, [String])] = [
            ([0], 2, ["duckduckgo", "google", "wikipedia", "youtube", "idealo", "brave", "spotlight", "finder"]),
            ([0], 4, ["duckduckgo", "wikipedia", "youtube", "google", "idealo", "brave", "spotlight", "finder"]),
            ([3], 0, ["youtube", "google", "duckduckgo", "wikipedia", "idealo", "brave", "spotlight", "finder"]),
            ([0, 1], 3, ["wikipedia", "google", "duckduckgo", "youtube", "idealo", "brave", "spotlight", "finder"]),
            ([1, 2], 0, ["duckduckgo", "wikipedia", "google", "youtube", "idealo", "brave", "spotlight", "finder"]),
        ]
        for (offsets, gap, expected) in cases {
            var settings = GestoSettings()
            settings.moveSearchMenuEntries(fromOffsets: offsets, toOffset: gap)
            #expect(settings.searchMenuEntries.map(\.id) == expected)
        }
    }

    @Test func moveByOffsetClampsAtTheEnds() {
        var settings = GestoSettings()
        settings.moveSearchMenuEntry(id: "google", by: -1)
        #expect(settings.searchMenuEntries.first?.id == "google")
        settings.moveSearchMenuEntry(id: "finder", by: 1)
        #expect(settings.searchMenuEntries.last?.id == "finder")
    }

    @Test func moveByOffsetSwapsNeighbours() {
        var settings = GestoSettings()
        settings.moveSearchMenuEntry(id: "duckduckgo", by: -1)
        #expect(Array(settings.searchMenuEntries.map(\.id).prefix(3)) == ["duckduckgo", "google", "wikipedia"])
        settings.moveSearchMenuEntry(id: "google", by: 1)
        #expect(Array(settings.searchMenuEntries.map(\.id).prefix(3)) == ["duckduckgo", "wikipedia", "google"])
    }

    @Test func moveIgnoresOutOfRangeOffsetsAndUnknownIDs() {
        var settings = GestoSettings()
        let before = settings.searchMenuEntries
        settings.moveSearchMenuEntries(fromOffsets: IndexSet(integer: 99), toOffset: 0)
        settings.moveSearchMenuEntry(id: "nope", by: 1)
        #expect(settings.searchMenuEntries == before)
    }
}
