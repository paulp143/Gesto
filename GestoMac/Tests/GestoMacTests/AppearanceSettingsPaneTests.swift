import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Appearance settings pane")
struct AppearanceSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    @Test("duration text uses singular for one")
    func durationTextUsesSingularForOne() {
        #expect(AppearanceSettingsPane.durationText(seconds: 1) == "Hilfeleiste: 1 Sekunde")
    }

    @Test("duration text uses plural otherwise", arguments: [4, 15])
    func durationTextUsesPluralOtherwise(seconds: Int) {
        #expect(AppearanceSettingsPane.durationText(seconds: seconds) == "Hilfeleiste: \(seconds) Sekunden")
    }

    @Test("activation toggle title is German")
    func activationToggleTitleIsGerman() {
        #expect(AppearanceSettingsPane.helpBarOnActivationTitle == "Hilfeleiste beim App-Wechsel zeigen")
    }

    @Test("liquid glass title is German")
    func liquidGlassTitleIsGerman() {
        #expect(AppearanceSettingsPane.liquidGlassTitle == "Liquid Glass verwenden")
    }

    @Test("liquid glass hint depends on support")
    func liquidGlassHintDependsOnSupport() {
        #expect(AppearanceSettingsPane.liquidGlassHint(isSupported: false) == "Erfordert macOS 26 oder neuer")
        #expect(AppearanceSettingsPane.liquidGlassHint(isSupported: true) == "Gilt für die Hilfeleiste und das App-Menü.")
    }

    @Test("lays out with and without liquid glass support", arguments: [true, false])
    func laysOutWithAndWithoutLiquidGlassSupport(isSupported: Bool) {
        let dependencies = makeTestSettingsDependencies()
        let host = NSHostingController(rootView: AppearanceSettingsPane(
            settings: dependencies.settings,
            isLiquidGlassSupported: isSupported
        ))
        #expect(host.view.fittingSize.height > 0)
        // Rendering with `isLiquidGlassSupported: false` must not mutate the persisted preference.
        #expect(dependencies.settings.liquidGlassEnabled == true)
    }

    @Test("liquid glass reset only where the switch is usable", arguments: [
        (true, true, true),
        (true, false, false),
        (false, true, false),
        (false, false, false),
    ])
    func liquidGlassResetTable(isSupported: Bool, isModified: Bool, expected: Bool) {
        #expect(AppearanceSettingsPane.showsLiquidGlassReset(isSupported: isSupported, isModified: isModified) == expected)
    }

    @Test("sub panel with the duration is taller than without it")
    func durationSubPanelIsHiddenWhenOff() {
        let on = makeTestSettingsDependencies()
        let off = makeTestSettingsDependencies()
        off.settings.showsHelpBarOnActivation = false
        let onHeight = NSHostingController(rootView: AppearanceSettingsPane(settings: on.settings)).view.fittingSize.height
        let offHeight = NSHostingController(rootView: AppearanceSettingsPane(settings: off.settings)).view.fittingSize.height
        #expect(onHeight > offHeight)
    }

    @Test("section symbols exist")
    func sectionSymbolsExist() {
        for name in [AppearanceSettingsPane.helpBarSectionSymbol, AppearanceSettingsPane.materialSectionSymbol] {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
        }
    }
}
