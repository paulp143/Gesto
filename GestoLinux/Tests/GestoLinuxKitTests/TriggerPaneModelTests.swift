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

    @Test func warningsFollowTheLinuxRules() {
        #expect(TriggerPaneModel.warnings(.optionPrimaryButtonDrag).contains(LinuxTriggerPresentation.message(TriggerConflict.windowManagerDrag)))
        #expect(TriggerPaneModel.warnings(.middleButtonDrag).isEmpty)
    }
}
