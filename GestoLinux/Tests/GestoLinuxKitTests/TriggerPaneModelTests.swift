import GestoCore
import Testing
@testable import GestoLinuxKit

/// The choices of the trigger dropdown on Linux (issue #282).
@Suite("Trigger pane model")
struct TriggerPaneModelTests {
    @Test func dropdownListsTheFivePresetsThenTheCustomEntry() {
        #expect(TriggerPaneModel.dropdownItems().count == 6)
        #expect(TriggerPaneModel.dropdownItems().last == "Eigener Auslöser …")
        #expect(TriggerPaneModel.selectedIndex(for: .middleButtonDrag) == 1)
    }

    @Test func customTriggersSelectTheCustomEntry() throws {
        let custom = try #require(GestureTrigger(button: .other(3)))
        #expect(TriggerPaneModel.selectedIndex(for: custom) == 5)
        #expect(TriggerPaneModel.preset(at: 5) == nil)
        #expect(TriggerPaneModel.preset(at: 2) == .optionPrimaryButtonDrag)
    }

    @Test func summaryAddsTheDetail() {
        #expect(TriggerPaneModel.summary(.secondaryButtonDrag).hasPrefix("Rechtsklick ziehen – "))
    }

    @Test(arguments: [
        (PointerModifiers.control, "Strg", "Ctrl"), (.option, "Alt", "Alt"), (.shift, "Umschalt", "Shift"),
        (.command, "Super", "Super"),
    ])
    func oneModifierAloneIsWarnedAboutUnderWayland(modifier: PointerModifiers, german: String, english: String) throws {
        let trigger = try #require(GestureTrigger(holding: modifier))
        // Only GNOME Wayland offers modifiers under Wayland, and it does not offer Super at all.
        #expect(!TriggerPaneModel.warnings(trigger, session: .wayland).contains { $0.hasPrefix("Wer ") })
        for session in [LinuxSession.gnomeWayland] where LinuxTriggerMapping.isOffered(trigger, session: session) {
            let lines = TriggerPaneModel.warnings(trigger, session: session)
            #expect(lines.contains("Wer \(german) hält und die Maus bewegt, verliert danach Klick, Mausrad, Ziehen und Kürzel mit dieser Taste, zum Beispiel \(german)+Klick. Besser ist eine Kombination wie Strg+Alt."))
            Localization.$override.withValue(.english) {
                #expect(TriggerPaneModel.warnings(trigger, session: session).contains("After holding \(english) and moving the mouse, clicking, the scroll wheel, dragging and shortcuts with that key are lost, for example \(english)+click. A combination such as Ctrl+Alt is better."))
            }
        }
        if modifier == .command {
            #expect(!TriggerPaneModel.warnings(trigger, session: .gnomeWayland).contains { $0.hasPrefix("Wer ") })
        }
        #expect(!TriggerPaneModel.warnings(trigger).contains { $0.hasPrefix("Wer ") })
        #expect(!TriggerPaneModel.warnings(trigger, session: .x11).contains { $0.hasPrefix("Wer ") })
    }

    @Test func combinationsButtonsAndKeysGetNoSingleModifierWarning() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")), modifiers: [.control])
        let combination = try #require(GestureTrigger(holding: [.control, .option]))
        for trigger in [combination, key, .optionPrimaryButtonDrag, .secondaryButtonDrag] {
            #expect(LinuxTriggerPresentation.waylandSingleModifierWarning(trigger) == nil)
        }
    }

    @Test func warningsFollowTheLinuxRules() {
        #expect(TriggerPaneModel.warnings(.optionPrimaryButtonDrag).contains(LinuxTriggerPresentation.message(TriggerConflict.windowManagerDrag)))
        #expect(TriggerPaneModel.warnings(.middleButtonDrag).isEmpty)
    }
}
