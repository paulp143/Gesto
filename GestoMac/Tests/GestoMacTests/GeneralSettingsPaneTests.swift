import AppKit
import SwiftUI
import Testing

@MainActor
@Suite("General settings pane")
struct GeneralSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    @Test("duration text uses singular for one")
    func durationTextUsesSingularForOne() {
        #expect(GeneralSettingsPane.durationText(seconds: 1) == "Hilfeleiste: 1 Sekunde")
    }

    @Test("duration text uses plural otherwise", arguments: [4, 15])
    func durationTextUsesPluralOtherwise(seconds: Int) {
        #expect(GeneralSettingsPane.durationText(seconds: seconds) == "Hilfeleiste: \(seconds) Sekunden")
    }

    @Test("activation toggle title is German")
    func activationToggleTitleIsGerman() {
        #expect(GeneralSettingsPane.helpBarOnActivationTitle == "Hilfeleiste beim App-Wechsel zeigen")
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
            startTutorial: {}
        ))
        #expect(host.view.fittingSize.height > 0)
    }

    @Test("liquid glass title is German")
    func liquidGlassTitleIsGerman() {
        #expect(GeneralSettingsPane.liquidGlassTitle == "Liquid Glass verwenden")
    }

    @Test("liquid glass hint depends on support")
    func liquidGlassHintDependsOnSupport() {
        #expect(GeneralSettingsPane.liquidGlassHint(isSupported: false) == "Erfordert macOS 26 oder neuer")
        #expect(GeneralSettingsPane.liquidGlassHint(isSupported: true) == GeneralSettingsPane.liquidGlassHint)
    }

    @Test("lays out with and without liquid glass support", arguments: [true, false])
    func laysOutWithAndWithoutLiquidGlassSupport(isSupported: Bool) {
        let dependencies = makeTestSettingsDependencies()
        let host = NSHostingController(rootView: GeneralSettingsPane(
            settings: dependencies.settings,
            launchAtLogin: dependencies.launchAtLogin,
            startTutorial: {},
            isLiquidGlassSupported: isSupported
        ))
        #expect(host.view.fittingSize.height > 0)
    }

    @Test("unsupported switch does not change the setting")
    func unsupportedSwitchDoesNotChangeTheSetting() {
        let dependencies = makeTestSettingsDependencies()
        let host = NSHostingController(rootView: GeneralSettingsPane(
            settings: dependencies.settings,
            launchAtLogin: dependencies.launchAtLogin,
            startTutorial: {},
            isLiquidGlassSupported: false
        ))
        _ = host.view.fittingSize
        #expect(dependencies.settings.liquidGlassEnabled == true)
    }
}
