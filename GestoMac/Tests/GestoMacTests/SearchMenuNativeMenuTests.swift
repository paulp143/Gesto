import AppKit
import GestoCore
import Testing

@MainActor
@Suite("Search menu native menu")
struct SearchMenuNativeMenuTests {
    init() {
        // The test bundle has no host app; AppKit menus need an application object.
        _ = NSApplication.shared
    }

    private let query = SearchQuery(selection: "swift")!

    @Test func oneItemPerEnabledEntryInOrder() throws {
        let content = try #require(SearchMenuContent(entries: SearchMenuEntry.defaults, query: query))
        let menu = SearchMenuNativeMenu.makeMenu(for: content) { _ in }
        #expect(menu.items.map(\.title) == SearchMenuEntry.defaults.map(\.title))
    }

    @Test func choosingAnItemHandsItsEntryAndTheQueryToTheHandler() throws {
        let content = try #require(SearchMenuContent(entries: SearchMenuEntry.defaults, query: query))
        var chosen: [SearchMenuSelection] = []
        let menu = SearchMenuNativeMenu.makeMenu(for: content) { chosen.append($0) }
        menu.performActionForItem(at: 1)
        #expect(chosen == [SearchMenuSelection(entry: SearchMenuEntry.defaults[1], query: query)])
    }

    @Test func disabledEntriesAreNotListed() throws {
        var entries = SearchMenuEntry.defaults
        entries[0].isEnabled = false
        let content = try #require(SearchMenuContent(entries: entries, query: query))
        let menu = SearchMenuNativeMenu.makeMenu(for: content) { _ in }
        #expect(!menu.items.map(\.title).contains("Google"))
        #expect(menu.items.count == SearchMenuEntry.defaults.count - 1)
    }

    @Test func pointerCoordinatesAreFlippedToAppKit() {
        // Primary screen 800 points high: a pointer at y 20 from the top is at y 780 from the bottom.
        let point = OverlayGeometry.appKitPoint(GesturePoint(x: 10, y: 20, timestamp: 0), primaryScreenHeight: 800)
        #expect(point == CGPoint(x: 10, y: 780))
    }
}
