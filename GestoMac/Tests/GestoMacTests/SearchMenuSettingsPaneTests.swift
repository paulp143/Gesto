import CoreGraphics
import Testing

@Suite("Search menu settings pane")
struct SearchMenuSettingsPaneTests {
    @Test func listHeightHasRoomForAtLeastOneRow() {
        #expect(SearchMenuSettingsPane.listHeight(rowCount: 0) == SearchMenuSettingsPane.rowHeight + 6)
    }

    @Test func listHeightGrowsWithTheRows() {
        #expect(SearchMenuSettingsPane.listHeight(rowCount: 3) == 3 * SearchMenuSettingsPane.rowHeight + 6)
    }

    @Test func listHeightStopsAtTheMaximumVisibleRows() {
        let maximum = CGFloat(SearchMenuSettingsPane.maximumVisibleRows) * SearchMenuSettingsPane.rowHeight + 6
        #expect(SearchMenuSettingsPane.listHeight(rowCount: 16) == maximum)
    }
}
