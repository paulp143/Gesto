import GestoCore
import AppKit
import Testing

/// Counts button actions.
@MainActor
private final class ActionCounter {
    var count = 0
}

@MainActor
@Suite("Permissions pane")
struct PermissionsSettingsPaneTests {
    @Test("status texts")
    func statusTexts() {
        #expect(PermissionsSettingsPane.statusText(isGranted: true) == "Zugriff auf die Bedienungshilfen ist erteilt.")
        #expect(PermissionsSettingsPane.statusText(isGranted: false) == "Zugriff auf die Bedienungshilfen fehlt.")
    }

    @Test("symbols exist", arguments: [true, false])
    func symbolsExist(_ isGranted: Bool) {
        let name = PermissionsSettingsPane.symbolName(isGranted: isGranted)
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }

    @Test("settings path matches the menu hint")
    func settingsPathMatchesMenuHint() {
        #expect(PermissionsSettingsPane.settingsPath == "Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen")
    }

    @Test("button action forwards")
    func buttonActionForwards() {
        let counter = ActionCounter()
        let pane = PermissionsSettingsPane(status: GestureStatusModel()) { counter.count += 1 }
        pane.openAccessibilitySettings()
        #expect(counter.count == 1)
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(PermissionsSettingsPane.sectionTitle == "Accessibility")
            #expect(PermissionsSettingsPane.statusText(isGranted: true) == "Access to Accessibility is granted.")
            #expect(PermissionsSettingsPane.statusText(isGranted: false) == "Access to Accessibility is missing.")
        }
    }
}
