import AppKit
import GestoCore
import Testing

@Suite("SettingsTab")
struct SettingsTabTests {
    @Test("tabs are in display order")
    func tabsAreInDisplayOrder() {
        #expect(SettingsTab.allCases == [.general, .appearance, .gestures, .apps, .appMenu, .searchMenu, .blocked, .permissions, .about])
    }

    @Test("German titles", arguments: [
        (SettingsTab.general, "Allgemein"),
        (SettingsTab.appearance, "Darstellung"),
        (SettingsTab.gestures, "Gesten"),
        (SettingsTab.apps, "Apps"),
        (SettingsTab.blocked, "Gesperrt"),
        (SettingsTab.appMenu, "App-Menü"),
        (SettingsTab.searchMenu, "Such-Menü"),
        (SettingsTab.permissions, "Berechtigungen"),
        (SettingsTab.about, "Über Gesto"),
    ])
    func germanTitles(_ tab: SettingsTab, _ title: String) {
        #expect(tab.title == title)
    }

    @Test("English titles (issue #264)", arguments: [
        (SettingsTab.general, "General"),
        (SettingsTab.appearance, "Appearance"),
        (SettingsTab.gestures, "Gestures"),
        (SettingsTab.apps, "Apps"),
        (SettingsTab.blocked, "Blocked"),
        (SettingsTab.appMenu, "App Menu"),
        (SettingsTab.searchMenu, "Search Menu"),
        (SettingsTab.permissions, "Permissions"),
        (SettingsTab.about, "About Gesto"),
    ])
    func englishTitles(_ tab: SettingsTab, _ title: String) {
        Localization.$override.withValue(.english) {
            #expect(tab.title == title)
        }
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

    @Test("sidebar nil keeps the current tab")
    @MainActor
    func sidebarNilKeepsTab() {
        let selection = SettingsTabSelection()
        selection.tab = .apps
        selection.sidebarTab = nil
        #expect(selection.tab == .apps)
    }

    @Test("sidebar selection sets the tab")
    @MainActor
    func sidebarSelectionSetsTab() {
        let selection = SettingsTabSelection()
        selection.sidebarTab = .apps
        #expect(selection.tab == .apps)
    }
}
