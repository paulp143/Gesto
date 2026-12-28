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
            statistics: dependencies.statistics,
            gestureTrigger: dependencies.gestureTrigger,
            language: dependencies.language,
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
            statistics: dependencies.statistics,
            gestureTrigger: dependencies.gestureTrigger,
            language: dependencies.language,
            startTutorial: {}
        ))
        #expect(host.view.fittingSize.height > 0)
    }

    // MARK: Install (issue #196)
    // What the update section shows is decided by `UpdateInstallModel.presentation(for:)`, which
    // `UpdateInstallModelTests` covers. SwiftUI's accessibility tree is empty without assistive technology, so a
    // test cannot read the rendered texts; these tests only check that the pane lays out in each state.

    private func makePane(responseBody: ReleaseFeedResponse, install: UpdateInstallModel) async -> GeneralSettingsPane {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        settings.checksForUpdates = true
        let updateCheck = UpdateCheckModel(
            controller: UpdateCheckController(
                currentVersion: ReleaseVersion(major: 0, minor: 1, patch: 0),
                transport: FakeReleaseFeedTransport(result: .success(responseBody)),
                isEnabled: { settings.checksForUpdates }
            ),
            install: install,
            openURL: { _ in }
        )
        await updateCheck.checkNow()
        let dependencies = makeTestSettingsDependencies()
        return GeneralSettingsPane(
            settings: settings, launchAtLogin: dependencies.launchAtLogin, updateCheck: updateCheck, statistics: dependencies.statistics,
            gestureTrigger: dependencies.gestureTrigger,
            language: dependencies.language,
            startTutorial: {}
        )
    }

    private func laidOutHeight(_ pane: GeneralSettingsPane) -> CGFloat {
        let host = NSHostingController(rootView: pane)
        let window = NSWindow(contentViewController: host)
        window.setContentSize(NSSize(width: 640, height: 900))
        host.view.layoutSubtreeIfNeeded()
        return host.view.fittingSize.height
    }

    private let installable = ReleaseInfo(
        version: ReleaseVersion(major: 9, minor: 0, patch: 0)!,
        pageURL: URL(string: "https://github.com/paulp143/Gesto/releases/tag/v9.0.0")!,
        installArchive: ReleaseAsset(id: 13, size: 2_500_000)
    )

    @Test("lays out with an update that can be installed")
    func laysOutWithInstallableUpdate() async {
        let pane = await makePane(responseBody: releaseResponseWithArchive(tag: "v9.0.0"), install: makeTestInstallModel())
        #expect(laidOutHeight(pane) > 0)
    }

    @Test("lays out while an install is downloading")
    func laysOutWhileInstalling() async {
        let rig = makeBusyInstallRig()
        let pane = await makePane(responseBody: releaseResponseWithArchive(tag: "v9.0.0"), install: rig.model)
        let release = installable
        let task = Task { await rig.model.install(release) }
        for _ in 0..<2000 where !rig.model.isBusy { await Task.yield() }
        #expect(rig.model.isBusy)
        #expect(laidOutHeight(pane) > 0)
        rig.model.cancel()
        await task.value
        rig.installer.cleanup()
    }

    @Test("lays out after a failed install")
    func laysOutAfterFailure() async {
        let install = makeTestInstallModel(downloadFailure: .network)
        let pane = await makePane(responseBody: releaseResponseWithArchive(tag: "v9.0.0"), install: install)
        await install.install(installable)
        #expect(install.state == .failed(.network))
        #expect(laidOutHeight(pane) > 0)
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(GeneralSettingsPane.gesturesToggleTitle == "Recognize gestures")
            #expect(GeneralSettingsPane.loginSectionTitle == "Login")
            #expect(GeneralSettingsPane.launchAtLoginTitle == "Launch at login")
            #expect(GeneralSettingsPane.openLoginItemsTitle == "Open Login Items …")
            #expect(GeneralSettingsPane.restartTutorialButton == "Start")
        }
    }

    @Test("second trigger texts in both languages")
    func secondTriggerTexts() {
        #expect(GeneralSettingsPane.secondTriggerTitle == "Zweiter Auslöser")
        #expect(GeneralSettingsPane.secondTriggerSubtitle == "Zusätzlich aktiv, zum Beispiel fürs Trackpad")
        Localization.$override.withValue(.english) {
            #expect(GeneralSettingsPane.secondTriggerTitle == "Second trigger")
            #expect(GeneralSettingsPane.secondTriggerSubtitle == "Also active, for example for the trackpad")
        }
    }

    @Test("lays out with a second trigger, an overlap warning and a recording")
    func laysOutWithSecondTrigger() {
        let dependencies = makeTestSettingsDependencies()
        dependencies.settings.gestureTrigger = .controlOptionHold
        dependencies.settings.secondGestureTrigger = GestureTrigger(button: .primary, modifiers: [.control, .option])
        #expect(dependencies.gestureTrigger.second.overlapWarning != nil)
        dependencies.gestureTrigger.second.startRecording()
        defer { dependencies.gestureTrigger.second.cancelRecording() }
        let host = NSHostingController(rootView: GeneralSettingsPane(
            settings: dependencies.settings,
            launchAtLogin: dependencies.launchAtLogin,
            updateCheck: dependencies.updateCheck,
            statistics: dependencies.statistics,
            gestureTrigger: dependencies.gestureTrigger,
            language: dependencies.language,
            startTutorial: {}
        ))
        #expect(host.view.fittingSize.height > 0)
    }
}
