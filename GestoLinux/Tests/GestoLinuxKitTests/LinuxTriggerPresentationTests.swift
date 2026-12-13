import GestoCore
import Testing
@testable import GestoLinuxKit

/// German texts of the triggers on Linux (issue #282): modifiers are named Strg, Alt, Umschalt and Super.
@Suite("Linux trigger presentation")
struct LinuxTriggerPresentationTests {
    @Test func presetsKeepTheirNames() {
        #expect(LinuxTriggerPresentation.displayName(.secondaryButtonDrag) == "Rechtsklick ziehen")
        #expect(LinuxTriggerPresentation.displayName(.middleButtonDrag) == "Mittelklick ziehen")
        #expect(LinuxTriggerPresentation.displayName(.optionPrimaryButtonDrag) == "Alt + Linksklick ziehen")
        #expect(LinuxTriggerPresentation.displayName(.controlPrimaryButtonDrag) == "Strg + Linksklick ziehen")
        #expect(LinuxTriggerPresentation.displayName(.shiftPrimaryButtonDrag) == "Umschalt + Linksklick ziehen")
    }

    @Test func modifiersAreJoinedInTheFixedOrder() throws {
        let trigger = try #require(GestureTrigger(button: .middle, modifiers: [.command, .control, .option]))
        #expect(LinuxTriggerPresentation.displayName(trigger) == "Strg+Alt+Super + Mittelklick ziehen")
    }

    @Test func sideButtonsAndKeysAreNamed() throws {
        #expect(LinuxTriggerPresentation.displayName(try #require(GestureTrigger(button: .other(3)))) == "Maustaste 4 ziehen")
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")), modifiers: [.control])
        #expect(LinuxTriggerPresentation.displayName(key) == "Strg + F9 halten")
        #expect(LinuxTriggerPresentation.displayName(try #require(GestureTrigger(holding: [.control, .option]))) == "Strg+Alt halten")
    }

    @Test func howToAndHintsNameTheTrigger() throws {
        #expect(LinuxTriggerPresentation.howTo(.secondaryButtonDrag) == "Rechte Maustaste halten, ziehen, loslassen.")
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        #expect(LinuxTriggerPresentation.howTo(key) == "F9 halten, die Maus bewegen, loslassen.")
        #expect(LinuxTriggerPresentation.noStrokeHint(key) == "Nicht bewegt. F9 halten, die Maus bewegen, loslassen.")
        #expect(LinuxTriggerPresentation.noStrokeHint(.middleButtonDrag).hasPrefix("Nur geklickt. "))
    }

    @Test func conflictsHaveLinuxTexts() {
        #expect(LinuxTriggerPresentation.message(TriggerConflict.windowManagerDrag).hasPrefix("Alt oder Super"))
        #expect(LinuxTriggerPresentation.message(TriggerConflict.desktopOverviewKey).contains("GNOME"))
        #expect(LinuxTriggerPresentation.message(TriggerConflict.controlClickIsSecondaryClick).isEmpty)
    }

    @Test func waylandHintNamesTheLimit() {
        #expect(LinuxTriggerPresentation.waylandHint == "Unter Wayland gelten nur Maustasten ohne Zusatztasten.")
        #expect(LinuxTriggerPresentation.customChoiceTitle == "Eigener Auslöser …")
    }

    @Test func gesturesHintNamesTheTrigger() {
        #expect(LinuxTriggerPresentation.gesturesHint(.secondaryButtonDrag)
            == "Halte den Auslöser („Rechtsklick ziehen“) und ziehe in die Richtungen, die die Pfeile zeigen.")
    }
}
