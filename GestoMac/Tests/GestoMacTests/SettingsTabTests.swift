import AppKit
import Testing

@Suite("SettingsTab")
struct SettingsTabTests {
    @Test("tabs are in display order")
    func tabsAreInDisplayOrder() {
        #expect(SettingsTab.allCases == [.general, .gestures, .apps, .blocked, .appMenu, .permissions])
    }

    @Test("German titles", arguments: [
        (SettingsTab.general, "Allgemein"),
        (SettingsTab.gestures, "Gesten"),
        (SettingsTab.apps, "Apps"),
        (SettingsTab.blocked, "Gesperrt"),
        (SettingsTab.appMenu, "App-Menü"),
        (SettingsTab.permissions, "Berechtigungen"),
    ])
    func germanTitles(_ tab: SettingsTab, _ title: String) {
        #expect(tab.title == title)
    }

    @Test("every symbol exists in SF Symbols", arguments: SettingsTab.allCases)
    func symbolExists(_ tab: SettingsTab) {
        #expect(NSImage(systemSymbolName: tab.systemImage, accessibilityDescription: nil) != nil)
    }

    @Test("symbols are distinct")
    func symbolsAreDistinct() {
        #expect(Set(SettingsTab.allCases.map(\.systemImage)).count == SettingsTab.allCases.count)
    }

    @Test("selection defaults to general")
    @MainActor
    func selectionDefaultsToGeneral() {
        #expect(SettingsTabSelection().tab == .general)
    }
}
