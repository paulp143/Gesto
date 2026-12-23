import Testing
@testable import GestoLinuxKit

@Suite("Settings dialog rule")
struct SettingsDialogRuleTests {
    private func window(_ app: String?, isNormal: Bool) -> ActiveWindow {
        ActiveWindow(id: 7, appIdentifier: app, isNormal: isNormal)
    }

    @Test(arguments: ["gesto-settings", "Gesto-Settings"])
    func theSettingsAppIsRecognizedInAnyCase(identifier: String) {
        #expect(SettingsDialogRule.isSettingsApp(identifier))
    }

    @Test func otherAppsAndNoAppAreNot() {
        #expect(!SettingsDialogRule.isSettingsApp("brave-browser"))
        #expect(!SettingsDialogRule.isSettingsApp(nil))
    }

    @Test func aDialogOfTheSettingsBlocks() {
        #expect(SettingsDialogRule.blocksGestures(window("gesto-settings", isNormal: false)))
    }

    @Test func theMainWindowAndForeignDialogsDoNotBlock() {
        #expect(!SettingsDialogRule.blocksGestures(window("gesto-settings", isNormal: true)))
        #expect(!SettingsDialogRule.blocksGestures(window("org.gnome.Nautilus", isNormal: false)))
        #expect(!SettingsDialogRule.blocksGestures(nil))
    }
}
