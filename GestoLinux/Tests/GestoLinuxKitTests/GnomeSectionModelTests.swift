import GestoCore
import Testing
@testable import GestoLinuxKit

private let uuid = "gesto@paulp143.github.io"

/// What happens when the switch is used, with the settings and the copy replaced.
private final class Recorder {
    var steps: [String] = []
    var enabled = ["a@x", "b@x"]
    var disabled = ["c@x", uuid]
    var hasCopy = false
    var copyFails = false
    var removeFails = false
    var refusedKeys: Set<String> = []

    private struct Failed: Error {}

    var desktop: GnomeSectionModel.Desktop {
        GnomeSectionModel.Desktop(
            isInstalled: { self.hasCopy },
            install: {
                self.steps.append("install")
                if self.copyFails { throw Failed() }
            },
            remove: {
                self.steps.append("remove")
                if self.removeFails { throw Failed() }
            },
            enabled: { self.enabled },
            disabled: { self.disabled },
            setEnabled: { self.write("enabled") ? (self.enabled = $0, true).1 : false },
            setDisabled: { self.write("disabled") ? (self.disabled = $0, true).1 : false }
        )
    }

    private func write(_ key: String) -> Bool {
        steps.append(key)
        return !refusedKeys.contains(key)
    }
}

@Suite("GNOME section")
struct GnomeSectionModelTests {
    private func facts(
        version: String? = "46.0", installed: Bool = true, enabled: Bool = true,
        answer: GnomeExtensionFacts.Answer? = .extensionInfo(state: 1, version: "1.0.0")
    ) -> GnomeExtensionFacts {
        GnomeExtensionFacts(
            isGnomeSession: true, shellVersion: version, isInstalled: installed, installedVersion: "1.0.0",
            isEnabled: enabled, answer: answer
        )
    }

    private func content(
        _ facts: GnomeExtensionFacts?, settingsAvailable: Bool = true, extensionsOff: Bool = false,
        failure: GnomeSectionModel.Failure? = nil
    ) -> GnomeSectionModel.Content {
        GnomeSectionModel.content(
            facts: facts, settingsAvailable: settingsAvailable, userExtensionsDisabled: extensionsOff, failure: failure
        )
    }

    // MARK: Lists

    @Test func enablingAddsOnlyTheOwnExtensionAndTakesItOffTheDisabledList() {
        let lists = GnomeSectionModel.enabling(enabled: ["a@x", "b@x"], disabled: ["c@x", uuid, "d@x"])
        #expect(lists.enabled == ["a@x", "b@x", uuid])
        #expect(lists.disabled == ["c@x", "d@x"])
        let again = GnomeSectionModel.enabling(enabled: [uuid, "a@x"], disabled: [])
        #expect(again.enabled == [uuid, "a@x"])
    }

    @Test func disablingRemovesOnlyTheOwnExtension() {
        #expect(GnomeSectionModel.disabling(enabled: ["a@x", uuid, "b@x"]) == ["a@x", "b@x"])
    }

    @Test func theDisabledListWinsOverTheEnabledOne() {
        #expect(GnomeSectionModel.isEnabled(enabled: [uuid], disabled: ["a@x"]))
        #expect(!GnomeSectionModel.isEnabled(enabled: [uuid], disabled: [uuid]))
        #expect(!GnomeSectionModel.isEnabled(enabled: [], disabled: []))
    }

    // MARK: Switching

    @Test func turningOnCopiesFirstAndThenChangesBothLists() {
        let recorder = Recorder()
        #expect(GnomeSectionModel.turnOn(recorder.desktop) == nil)
        #expect(recorder.steps == ["install", "disabled", "enabled"])
        #expect(recorder.enabled == ["a@x", "b@x", uuid])
        #expect(recorder.disabled == ["c@x"])
    }

    @Test func aFailedCopyChangesNoSetting() {
        let recorder = Recorder()
        recorder.copyFails = true
        #expect(GnomeSectionModel.turnOn(recorder.desktop) == .copyFailed)
        #expect(recorder.steps == ["install"])
        #expect(recorder.enabled == ["a@x", "b@x"])
        #expect(recorder.disabled == ["c@x", uuid])
    }

    @Test(arguments: ["disabled", "enabled"])
    func aRefusedSettingIsReported(key: String) {
        let recorder = Recorder()
        recorder.refusedKeys = [key]
        #expect(GnomeSectionModel.turnOn(recorder.desktop) == .settingFailed)
        // The copy made just now goes again.
        #expect(recorder.steps.last == "remove")
    }

    @Test(arguments: ["disabled", "enabled"])
    func aCopyThatWasThereStaysWhenASettingIsRefused(key: String) {
        let recorder = Recorder()
        recorder.hasCopy = true
        recorder.refusedKeys = [key]
        #expect(GnomeSectionModel.turnOn(recorder.desktop) == .settingFailed)
        #expect(!recorder.steps.contains("remove"))
    }

    @Test func turningOffRemovesTheEntryAndThenTheCopy() {
        let recorder = Recorder()
        recorder.enabled = ["a@x", uuid]
        #expect(GnomeSectionModel.turnOff(recorder.desktop) == nil)
        #expect(recorder.steps == ["enabled", "remove"])
        #expect(recorder.enabled == ["a@x"])
        #expect(recorder.disabled == ["c@x", uuid])
    }

    @Test func turningOffKeepsTheCopyWhenTheSettingStays() {
        let recorder = Recorder()
        recorder.enabled = [uuid]
        recorder.refusedKeys = ["enabled"]
        #expect(GnomeSectionModel.turnOff(recorder.desktop) == .settingFailed)
        #expect(recorder.steps == ["enabled"])
    }

    @Test func aCopyThatCannotBeDeletedIsReported() {
        let recorder = Recorder()
        recorder.removeFails = true
        #expect(GnomeSectionModel.turnOff(recorder.desktop) == .removeFailed)
    }

    // MARK: Content

    @Test func beforeTheShellAnsweredTheSwitchIsLocked() {
        let content = content(nil)
        #expect(content.status == "Status wird geprüft …")
        #expect(!content.isSwitchSensitive && !content.isSwitchOn)
        #expect(content.state == nil)
    }

    @Test func everyStateHasItsTextAndSwitch() {
        let off = content(facts(installed: false, enabled: false, answer: nil))
        #expect(off.state == .off && !off.isSwitchOn && off.isSwitchSensitive)
        #expect(off.status == "Ausgeschaltet. Gesten wirken in allen Apps gleich.")
        let relogin = content(facts(answer: .unknownExtension))
        #expect(relogin.state == .needsRelogin && relogin.isSwitchOn)
        #expect(relogin.status == "Melde dich einmal ab und wieder an, damit GNOME die Erweiterung lädt.")
        #expect(content(facts()).status == "Aktiv. App-Profile wirken, solange Gesto läuft.")
        #expect(content(facts(answer: .extensionInfo(state: 3, version: "1.0.0"))).status
            == "GNOME konnte die Erweiterung nicht laden. Schalte sie aus und wieder ein und melde dich dann neu an.")
        let unsupported = content(facts(version: "47.1", installed: false, enabled: false))
        #expect(unsupported.status == "Gesto unterstützt GNOME Shell 46. Hier läuft GNOME Shell 47.1.")
        #expect(!unsupported.isSwitchSensitive)
    }

    /// Under an unsupported shell the switch stays usable while it is on, so it can be turned off.
    @Test func anUnsupportedShellKeepsTheSwitchUsableWhileItIsOn() {
        let on = content(facts(version: "47.1"))
        #expect(on.state == .unsupported(version: "47.1"))
        #expect(on.isSwitchOn && on.isSwitchSensitive)
        #expect(on.status == "Gesto unterstützt GNOME Shell 46. Hier läuft GNOME Shell 47.1.")
    }

    @Test func globallyDisabledExtensionsAreOnlyPointedOut() {
        let on = content(facts(), extensionsOff: true)
        #expect(on.status == "In GNOME sind Erweiterungen insgesamt ausgeschaltet. Schalte sie in der App „Erweiterungen“ ein.")
        #expect(on.isSwitchOn && on.isSwitchSensitive && on.notice == nil)
        #expect(on.state == .needsRelogin)
        let off = content(facts(installed: false, enabled: false), extensionsOff: true)
        #expect(off.status == "Ausgeschaltet. Gesten wirken in allen Apps gleich.")
        #expect(off.notice == "In GNOME sind Erweiterungen insgesamt ausgeschaltet. Schalte sie in der App „Erweiterungen“ ein.")
    }

    @Test func withoutTheSettingsSchemaNothingCanBeSwitched() {
        let content = content(facts(), settingsAvailable: false)
        #expect(!content.isSwitchSensitive)
        #expect(content.status == "Die GNOME-Einstellungen für Erweiterungen fehlen auf diesem System.")
    }

    @Test func aFailureIsShownBesideTheState() {
        #expect(content(facts(), failure: .copyFailed).notice
            == "Die Erweiterung konnte nicht kopiert werden. Es wurde nichts geändert.")
        #expect(content(facts(), failure: .settingFailed).notice == "Die GNOME-Einstellung konnte nicht geändert werden.")
        #expect(content(facts(), failure: .removeFailed).notice
            == "Die Erweiterung ist ausgeschaltet, ihre Dateien konnten aber nicht gelöscht werden.")
    }

    @Test func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(GnomeSectionModel.sectionTitle == "GNOME Extension")
            #expect(GnomeSectionModel.switchTitle == "Use the GNOME extension")
            #expect(GnomeSectionModel.explanation
                == "The extension tells Gesto which window is active, so app profiles work, and shows the HUD, line, help bar and menus. It only talks to Gesto on this computer. It reads selected text only for the search menu.")
            #expect(content(nil).status == "Checking status…")
            #expect(content(facts(installed: false, enabled: false)).status == "Off. Gestures work the same in all apps.")
            #expect(content(facts(answer: nil)).status == "Log out and back in once so GNOME loads the extension.")
            #expect(content(facts()).status == "Active. App profiles work while Gesto is running.")
            #expect(content(facts(answer: .extensionInfo(state: 4, version: "1.0.0"))).status
                == "GNOME could not load the extension. Turn it off and on again, then log in again.")
            #expect(content(facts(version: "45.2")).status == "Gesto supports GNOME Shell 46. This is GNOME Shell 45.2.")
            #expect(content(facts(), extensionsOff: true).status
                == "Extensions are turned off in GNOME. Turn them on in the “Extensions” app.")
            #expect(content(facts(), settingsAvailable: false).status
                == "The GNOME settings for extensions are missing on this system.")
            #expect(content(facts(), failure: .copyFailed).notice == "The extension could not be copied. Nothing was changed.")
            #expect(content(facts(), failure: .settingFailed).notice == "The GNOME setting could not be changed.")
            #expect(content(facts(), failure: .removeFailed).notice
                == "The extension is off, but its files could not be deleted.")
            #expect(GnomeSectionModel.appearanceHint(session: .gnomeWayland, state: .off)
                == "HUD, line and help bar need the GNOME extension to be active (General tab).")
        }
    }

    // MARK: What the session allows

    @Test func underX11NothingIsLockedOrHinted() {
        #expect(GnomeSectionModel.drawingSettingsAreEditable(session: .x11, state: nil))
        #expect(GnomeSectionModel.appearanceHint(session: .x11, state: nil) == nil)
        #expect(!GnomeSectionModel.showsWaylandTriggerHint(session: .x11, state: nil))
    }

    @Test func anotherWaylandStaysAsBefore() {
        #expect(!GnomeSectionModel.drawingSettingsAreEditable(session: .wayland, state: nil))
        #expect(GnomeSectionModel.appearanceHint(session: .wayland, state: nil) == AppearancePaneModel.waylandHint)
        #expect(GnomeSectionModel.showsWaylandTriggerHint(session: .wayland, state: nil))
    }

    /// The extension draws and takes the other triggers while it is active.
    @Test(arguments: [GnomeExtensionState.off, .needsRelogin, .active, .failed])
    func underGnomeAnActiveExtensionUnlocksDrawing(state: GnomeExtensionState) {
        #expect(GnomeSectionModel.drawingSettingsAreEditable(session: .gnomeWayland, state: state) == (state == .active))
        #expect(GnomeSectionModel.appearanceHint(session: .gnomeWayland, state: state) == (state == .active
            ? nil : "HUD, Linie und Hilfeleiste gibt es erst, wenn die GNOME-Erweiterung aktiv ist (Tab „Allgemein“)."))
        #expect(GnomeSectionModel.showsWaylandTriggerHint(session: .gnomeWayland, state: state) == (state != .active))
    }

    @Test func anExtensionThatCannotDrawUnlocksNoDrawingSettings() {
        let abilities = GnomeExtensionAbilities(drawsOverlay: false, offersExtendedTriggers: true)
        #expect(!GnomeSectionModel.drawingSettingsAreEditable(session: .gnomeWayland, state: .active, abilities: abilities))
        #expect(GnomeSectionModel.appearanceHint(session: .gnomeWayland, state: .active, abilities: abilities)
            == "Mit GNOME unter Wayland erscheinen noch kein HUD, keine Linie und keine Hilfeleiste. Diese Einstellungen wirken nur unter X11.")
    }

    @Test func theNoteBelowTheTriggerFollowsSessionStateAndTrigger() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        let modifiers = try #require(GestureTrigger(holding: [.control, .option]))
        func note(_ session: LinuxSession, _ state: GnomeExtensionState?, _ trigger: GestureTrigger) -> String? {
            GnomeSectionModel.triggerNote(session: session, state: state, trigger: trigger)
        }
        #expect(note(.x11, nil, key) == nil)
        #expect(note(.wayland, nil, .secondaryButtonDrag) == LinuxTriggerPresentation.waylandHint)
        for state in [GnomeExtensionState.off, .needsRelogin, .failed] {
            #expect(note(.gnomeWayland, state, .secondaryButtonDrag) == LinuxTriggerPresentation.waylandExtensionHint)
        }
        #expect(note(.gnomeWayland, .active, .secondaryButtonDrag) == nil)
        #expect(note(.gnomeWayland, .active, .optionPrimaryButtonDrag)
            == "Nach der Geste erreichen andere Tasten und Klicks die App erst, wenn die Zusatztaste losgelassen ist.")
        Localization.$override.withValue(.english) {
            #expect(note(.gnomeWayland, .active, .optionPrimaryButtonDrag)
                == "After the gesture, other keys and clicks only reach the app once the modifier key is released.")
        }
        #expect(note(.gnomeWayland, .active, modifiers)
            == "Während die Geste gezeichnet wird und bis die Taste losgelassen wird, erreichen andere Tasten und Klicks die App nicht.")
        #expect(note(.gnomeWayland, .active, key)?.contains("virtuelle Maschinen") == true)
    }

    @Test func aTriggerWithSuperSaysWhyItDoesNotApplyUnderGnomeWayland() throws {
        let trigger = try #require(GestureTrigger(holding: [.command, .option]))
        for state in [GnomeExtensionState.active, .off] {
            #expect(GnomeSectionModel.triggerNote(session: .gnomeWayland, state: state, trigger: trigger)
                == "Auslöser mit der Super-Taste gibt es unter GNOME-Wayland derzeit nicht: GNOME beansprucht die Taste selbst, Gesto erkennt ihr Loslassen nicht zuverlässig. Es gilt Rechtsklick ziehen.")
        }
        Localization.$override.withValue(.english) {
            #expect(GnomeSectionModel.triggerNote(session: .gnomeWayland, state: .active, trigger: trigger)
                == "Triggers with the Super key are currently not available under GNOME Wayland: GNOME uses the key itself, and Gesto cannot reliably see its release. Right-click and drag applies instead.")
        }
        #expect(GnomeSectionModel.triggerNote(session: .x11, state: nil, trigger: trigger) == nil)
    }

    /// Task 12 only changes `GnomeExtensionAbilities.current`; this is what follows from it.
    @Test func anExtensionThatCanDoMoreUnlocksWhileItIsActive() {
        let abilities = GnomeExtensionAbilities(drawsOverlay: true, offersExtendedTriggers: true)
        #expect(GnomeSectionModel.drawingSettingsAreEditable(session: .gnomeWayland, state: .active, abilities: abilities))
        #expect(GnomeSectionModel.appearanceHint(session: .gnomeWayland, state: .active, abilities: abilities) == nil)
        #expect(!GnomeSectionModel.showsWaylandTriggerHint(session: .gnomeWayland, state: .active, abilities: abilities))
        #expect(!GnomeSectionModel.drawingSettingsAreEditable(session: .gnomeWayland, state: .needsRelogin, abilities: abilities))
        #expect(GnomeSectionModel.appearanceHint(session: .gnomeWayland, state: .off, abilities: abilities)
            == "HUD, Linie und Hilfeleiste gibt es erst, wenn die GNOME-Erweiterung aktiv ist (Tab „Allgemein“).")
        #expect(GnomeSectionModel.showsWaylandTriggerHint(session: .gnomeWayland, state: .off, abilities: abilities))
    }
}
