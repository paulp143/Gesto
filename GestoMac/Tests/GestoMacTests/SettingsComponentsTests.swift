import GestoCore
import AppKit
import SwiftUI
import Testing

@MainActor
@Suite("SettingsComponents")
struct SettingsComponentsTests {
    private func height<V: View>(_ view: V) -> CGFloat {
        let host = NSHostingView(rootView: view.frame(width: 600))
        return host.fittingSize.height
    }

    @Test("reset button label names the setting")
    func resetAccessibilityLabel() {
        #expect(SettingsResetButton.accessibilityLabel(settingTitle: "Liquid Glass verwenden")
            == "Liquid Glass verwenden auf Standard zurücksetzen")
    }

    @Test("reset symbol exists")
    func resetSymbolExists() {
        #expect(NSImage(systemSymbolName: SettingsResetButton.systemImage, accessibilityDescription: nil) != nil)
    }

    @Test("row lays out with and without reset and subtitle")
    func rowLaysOut() {
        let view = Form {
            SettingsRow("A", subtitle: "B") { Toggle("A", isOn: .constant(true)) }
            SettingsRow("A", reset: {}) { Toggle("A", isOn: .constant(true)) }
        }
        .formStyle(.grouped)
        #expect(height(view) > 0)
    }

    @Test("sub panel lays out")
    func subPanelLaysOut() {
        #expect(height(SettingsSubPanel { Text("x") }) > 0)
    }

    @Test("section header lays out")
    func sectionHeaderLaysOut() {
        let view = Form {
            Section(header: SettingsSectionHeader(title: "T", systemImage: "gearshape")) { Text("x") }
        }
        .formStyle(.grouped)
        #expect(height(view) > 0)
    }

    @Test("header symbols of the remaining panes exist")
    func remainingPaneSymbolsExist() {
        for name in ["lock.shield", "app.badge", "globe"] {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
        }
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(SettingsResetButton.helpText == "Reset to Default")
            #expect(SettingsResetButton.accessibilityLabel(settingTitle: "Trigger") == "Reset Trigger to default")
        }
    }
}
