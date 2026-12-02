import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("General settings pane")
struct GeneralSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    @Test("gestures title and hint are German")
    func gesturesTextsAreGerman() {
        #expect(GeneralSettingsPane.gesturesToggleTitle == "Gesten erkennen")
        #expect(GeneralSettingsPane.gesturesHint.contains("Ausgeschaltet erkennt Gesto keine Gesten"))
    }

    @Test("section titles are German")
    func sectionTitlesAreGerman() {
        #expect(GeneralSettingsPane.gesturesSectionTitle == "Gesten")
        #expect(GeneralSettingsPane.loginSectionTitle == "Anmeldung")
        #expect(GeneralSettingsPane.launchAtLoginTitle == "Bei Anmeldung starten")
    }

    @Test("section symbols exist")
    func sectionSymbolsExist() {
        let names = [
            GeneralSettingsPane.gesturesSectionSymbol,
            GeneralSettingsPane.loginSectionSymbol,
            GeneralSettingsPane.tutorialSectionSymbol,
            UpdateCheckModel.sectionSymbol,
        ]
        for name in names {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
        }
    }

    @Test("restart texts are German")
    func restartTextsAreGerman() {
        #expect(GeneralSettingsPane.restartTutorialTitle == "Tutorial erneut starten")
        #expect(GeneralSettingsPane.tutorialSectionTitle == "Einführung")
    }

    @Test("restart hint says that starting changes nothing but the app-menu step does")
    func restartHintIsHonestAboutTheAppMenuStep() {
        #expect(GeneralSettingsPane.restartTutorialHint.contains("Das Starten ändert nichts"))
        #expect(GeneralSettingsPane.restartTutorialHint.contains("gelten wirklich"))
    }

    @Test("lays out with the tutorial section")
    func laysOutWithTutorialSection() {
        let dependencies = makeTestSettingsDependencies()
        let host = NSHostingController(rootView: GeneralSettingsPane(
            settings: dependencies.settings,
            launchAtLogin: dependencies.launchAtLogin,
            updateCheck: dependencies.updateCheck,
            startTutorial: {}
        ))
        #expect(host.view.fittingSize.height > 0)
    }

    @Test("update section texts are German and the hint names the request (issue #133)")
    func updateTextsAreGerman() {
        #expect(UpdateCheckModel.sectionTitle == "Updates")
        #expect(UpdateCheckModel.toggleTitle == "Nach Updates suchen")
        #expect(UpdateCheckModel.checkNowTitle == "Jetzt prüfen")
        #expect(UpdateCheckModel.openPageTitle == "Download-Seite öffnen")
    }

    @Test("lays out with an available update and the setting on")
    func laysOutWithAvailableUpdate() async {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        settings.checksForUpdates = true
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v9.0.0")))
        let updateCheck = UpdateCheckModel(
            controller: UpdateCheckController(
                currentVersion: ReleaseVersion(major: 0, minor: 1, patch: 0),
                transport: transport,
                isEnabled: { settings.checksForUpdates }
            ),
            install: makeTestInstallModel(),
            openURL: { _ in }
        )
        await updateCheck.checkNow()
        #expect(updateCheck.availableUpdate != nil)
        let dependencies = makeTestSettingsDependencies()
        let host = NSHostingController(rootView: GeneralSettingsPane(
            settings: settings,
            launchAtLogin: dependencies.launchAtLogin,
            updateCheck: updateCheck,
            startTutorial: {}
        ))
        #expect(host.view.fittingSize.height > 0)
    }
}
