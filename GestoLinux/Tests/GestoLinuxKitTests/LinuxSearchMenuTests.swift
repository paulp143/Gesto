import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxSearchMenu")
struct LinuxSearchMenuTests {
    private static func titles(_ items: [SearchMenuItem]) -> [String] { items.map(\.title) }

    @Test func theHintForHeldModifierKeysIsTheApprovedText() {
        #expect(LinuxSearchMenu.releaseModifiersHint == "Such-Menü: Bitte Umschalt-, Strg-, Alt- und AltGr-Taste loslassen")
    }

    @Test func defaultsShowTheWebEntriesAndFilesButNotSpotlight() {
        let items = LinuxSearchMenu.items(for: .default)
        let expectedWeb = SearchMenuEntry.defaults.filter { if case .web = $0.target { true } else { false } }
        #expect(items.count == expectedWeb.count + 1)
        #expect(Self.titles(items) == expectedWeb.map(\.title) + ["Dateien"])
        #expect(items.last?.kind == .files)
        #expect(!Self.titles(items).contains("Spotlight"))
    }

    @Test func disabledEntriesAreMissing() {
        var settings = GestoSettings.default
        settings.setSearchMenuEntry(id: "google", enabled: false)
        settings.setSearchMenuEntry(id: "finder", enabled: false)
        let items = LinuxSearchMenu.items(for: settings)
        #expect(!Self.titles(items).contains("Google"))
        #expect(!Self.titles(items).contains("Dateien"))
        #expect(Self.titles(items).first == "DuckDuckGo")
    }

    @Test func listOrderIsKept() {
        var settings = GestoSettings.default
        settings.moveSearchMenuEntry(id: "finder", by: -100)
        settings.moveSearchMenuEntry(id: "google", by: 3)
        let expected = settings.enabledSearchMenuEntries.filter(LinuxSearchMenu.isAvailable).map(LinuxSearchMenu.title(for:))
        #expect(Self.titles(LinuxSearchMenu.items(for: settings)) == expected)
        #expect(Self.titles(LinuxSearchMenu.items(for: settings)).first == "Dateien")
    }

    @Test func spotlightInFirstPlaceDoesNotChangeTheOrderOfTheOthers() {
        var settings = GestoSettings.default
        let before = Self.titles(LinuxSearchMenu.items(for: settings))
        settings.moveSearchMenuEntry(id: "spotlight", by: -100)
        #expect(settings.enabledSearchMenuEntries.first?.id == "spotlight")
        #expect(Self.titles(LinuxSearchMenu.items(for: settings)) == before)
    }

    @Test func spotlightIsNotAvailableAndFinderIsCalledFiles() throws {
        let spotlight = try #require(SearchMenuEntry.defaults.first { $0.id == "spotlight" })
        let finder = try #require(SearchMenuEntry.defaults.first { $0.id == "finder" })
        let google = try #require(SearchMenuEntry.defaults.first { $0.id == "google" })
        #expect(!LinuxSearchMenu.isAvailable(spotlight))
        #expect(LinuxSearchMenu.isAvailable(finder))
        #expect(LinuxSearchMenu.isAvailable(google))
        #expect(LinuxSearchMenu.title(for: finder) == "Dateien")
        #expect(LinuxSearchMenu.title(for: google) == "Google")
    }

    @Test func webItemsCarryTheTemplate() {
        let items = LinuxSearchMenu.items(for: .default)
        #expect(items.first?.kind == .web(urlTemplate: "https://www.google.com/search?q=%s"))
    }

    @Test func longTemplatesAreCutBeforeTheLineLimit() {
        var settings = GestoSettings.default
        for entry in SearchMenuEntry.defaults where !entry.isFixed {
            settings.removeSearchMenuEntry(id: entry.id)
        }
        for index in 0..<(SearchMenuEntry.maximumCount - 2) {
            let template = "https://a.example/" + String(repeating: "x", count: 1900) + "?q=%s"
            #expect(settings.addSearchWebEntry(name: "Lang \(index)", urlTemplate: template, id: "lang\(index)") == .done)
        }
        let items = LinuxSearchMenu.items(for: settings)
        let full = settings.enabledSearchMenuEntries.filter(LinuxSearchMenu.isAvailable).map(LinuxSearchMenu.title(for:))
        #expect(!items.isEmpty)
        #expect(items.count < full.count)
        #expect(AgentWireFormat.encode(.searchMenuOpen(items)).utf8.count <= LinuxSearchMenu.maximumEncodedBytes)
        #expect(Self.titles(items) == Array(full.prefix(items.count)))
        #expect(AgentWireFormat.encode(.searchMenuOpen(items)).utf8.count <= AgentWireFormat.maximumLineBytes)
    }
}
