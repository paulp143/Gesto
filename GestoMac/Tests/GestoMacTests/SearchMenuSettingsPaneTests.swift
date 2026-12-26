import CoreGraphics
import Testing

@MainActor
@Suite("Search menu settings pane")
struct SearchMenuSettingsPaneTests {
    @Test func listHeightHasRoomForAtLeastOneRow() {
        #expect(SearchMenuSettingsPane.listHeight(rowCount: 0) == SearchMenuSettingsPane.rowHeight + 6)
    }

    @Test func listHeightGrowsWithTheRows() {
        #expect(SearchMenuSettingsPane.listHeight(rowCount: 3) == 3 * SearchMenuSettingsPane.rowHeight + 6)
    }

    @Test func listHeightHasRoomForTheMaximumNumberOfEntries() {
        #expect(SearchMenuSettingsPane.listHeight(rowCount: 16) == 16 * SearchMenuSettingsPane.rowHeight + 6)
    }
}
