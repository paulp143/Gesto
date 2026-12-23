import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Settings tabs")
struct SettingsTabTests {
    private func titles(_ language: Language, showsBlocked: Bool = true) -> [String] {
        Localization.$override.withValue(language) {
            SettingsTab.visible(showsBlocked: showsBlocked).map(\.title)
        }
    }

    @Test func tabsAreInTheOrderOfMacOS() {
        #expect(titles(.german) == ["Allgemein", "Darstellung", "Gesten", "Apps", "Such-Menü", "Gesperrt", "Über Gesto"])
        #expect(titles(.english) == ["General", "Appearance", "Gestures", "Apps", "Search Menu", "Blocked", "About Gesto"])
    }

    @Test func theBlockedTabIsLeftOutWhenHidden() {
        #expect(titles(.german, showsBlocked: false) == ["Allgemein", "Darstellung", "Gesten", "Apps", "Such-Menü", "Über Gesto"])
    }

    @Test(arguments: [true, false])
    func generalIsTheFirstPage(showsBlocked: Bool) {
        let tabs = SettingsTab.visible(showsBlocked: showsBlocked)
        #expect(SettingsTab.index(of: .general, in: tabs) == 0)
        #expect(SettingsTab.index(of: .about, in: tabs) == tabs.count - 1)
    }

    @Test func aHiddenTabHasNoIndex() {
        #expect(SettingsTab.index(of: .blocked, in: SettingsTab.visible(showsBlocked: false)) == nil)
    }
}
