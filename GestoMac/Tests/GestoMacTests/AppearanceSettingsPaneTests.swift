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
    func durationPanelAddsHeightWhenOn() {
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

    // MARK: - Overlay sections (issue #177)

    @Test("preset titles are the shared German texts in display order")
    func presetTitlesInOrder() {
        let titles = OverlayPreset.allCases.map(OverlaySettingsText.presetTitle)
        #expect(titles == [
            "Unten Mitte", "Mitte", "Oben Mitte", "Oben links", "Oben rechts", "Unten links", "Unten rechts", "Am Zeiger",
        ])
        #expect(OverlaySettingsText.customPositionTitle == "Eigene Position")
    }

    @Test("section titles and texts are the shared German texts")
    func sectionTextsAreShared() {
        #expect(OverlaySettingsText.hudSectionTitle == "HUD")
        #expect(OverlaySettingsText.trailSectionTitle == "Linie")
        #expect(OverlaySettingsText.recognitionSectionTitle == "Erkennung")
        #expect(OverlaySettingsText.positionTitle == "Position")
        #expect(OverlaySettingsText.colorTitle == "Farbe")
        #expect(OverlaySettingsText.toleranceTitle == "Toleranz")
        #expect(OverlaySettingsText.toleranceSubtitle
            == "Strecke, die die Maus zurücklegen muss, bevor eine neue Richtung zählt. Kürzere Bewegungen gelten als Klick.")
        #expect(DirectionTolerance.Step.allCases.map(OverlaySettingsText.stepTitle) == ["niedrig", "mittel", "hoch"])
    }

    @Test("trail width and tolerance texts")
    func valueTexts() {
        #expect(OverlaySettingsText.trailWidthText(4) == "Linienbreite: 4 px")
        #expect(OverlaySettingsText.toleranceText(points: 20) == "20 px (mittel)")
        #expect(OverlaySettingsText.toleranceText(points: 10) == "10 px (niedrig)")
        #expect(OverlaySettingsText.toleranceText(points: 40) == "40 px (hoch)")
        #expect(OverlaySettingsText.toleranceText(points: 25) == "25 px")
    }

    @Test("the help bar hint no longer promises the bottom of the screen")
    func helpBarHintMentionsNoFixedPlace() {
        #expect(AppearanceSettingsPane.helpBarHint == "So lange bleibt die Hilfeleiste stehen. Ein Klick schließt sie früher.")
    }

    @Test("new section symbols exist")
    func overlaySectionSymbolsExist() {
        for name in [
            OverlaySettingsText.hudSectionSymbol,
            OverlaySettingsText.trailSectionSymbol,
            OverlaySettingsText.recognitionSectionSymbol,
        ] {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name)")
        }
    }

    @Test("an overlay reset action exists only for a modified setting")
    func resetActionOnlyWhenModified() {
        let dependencies = makeTestSettingsDependencies()
        #expect(dependencies.settings.resetAction(for: .hudPosition) == nil)
        dependencies.settings.hudPosition = .pointer
        let action = dependencies.settings.resetAction(for: .hudPosition)
        #expect(action != nil)
        action?()
        #expect(dependencies.settings.hudPosition == .bottomCenter)
    }

    @Test("the colour resets to the accent colour and leaves the width alone")
    func colorResetsOnItsOwn() {
        let dependencies = makeTestSettingsDependencies()
        dependencies.settings.trailWidth = 9
        #expect(dependencies.settings.resetAction(for: .trailColor) == nil)
        dependencies.settings.trailColor = .rgb(0xFF8800)
        let action = dependencies.settings.resetAction(for: .trailColor)
        #expect(action != nil)
        action?()
        #expect(dependencies.settings.trailColor == .accent)
        #expect(dependencies.settings.trailWidth == 9)
    }

    @Test("a colour still waiting from the wheel does not override the reset")
    func resetDropsThePendingColor() throws {
        let settings = makeTestSettingsDependencies().settings
        let timer = ManualOneShotTimer()
        let writer = SettlingWriter<TrailColor>(timer: timer)
        settings.trailColor = .rgb(0xFF8800)
        TrailSettingsSection.pick(Color(.sRGB, red: 0, green: 1, blue: 0), settings: settings, writer: writer)
        #expect(writer.pending == .rgb(0x00FF00))

        let reset = try #require(TrailSettingsSection.colorReset(settings: settings, writer: writer))
        reset()
        timer.fire()
        writer.flush() // The pane closes.
        #expect(settings.trailColor == .accent)
        #expect(writer.pending == nil)
        #expect(TrailSettingsSection.colorReset(settings: settings, writer: writer) == nil)
    }

    @Test("a picked colour is written once it rests, and the last one counts")
    func pickedColorIsWrittenOnceItRests() {
        let settings = makeTestSettingsDependencies().settings
        let timer = ManualOneShotTimer()
        let writer = SettlingWriter<TrailColor>(timer: timer)
        // The accent colour reported back is no choice, so nothing waits to be written.
        TrailSettingsSection.pick(.accentColor, settings: settings, writer: writer)
        #expect(timer.pendingDelay == nil)

        TrailSettingsSection.pick(Color(.sRGB, red: 1, green: 0, blue: 0), settings: settings, writer: writer)
        #expect(settings.trailColor == .accent)
        // Dragged on to the accent colour before the first step was written: the last step counts.
        TrailSettingsSection.pick(.accentColor, settings: settings, writer: writer)
        timer.fire()
        #expect(settings.trailColor == TrailColorConversion.trailColor(from: .accentColor))
        #expect(settings.trailColor != .accent)
    }

    @Test("the pane lays out with every overlay value, also a custom position and a custom colour")
    func laysOutWithOverlayValues() {
        let dependencies = makeTestSettingsDependencies()
        dependencies.settings.hudPosition = .screen(RelativePoint(x: 333, y: 777))
        dependencies.settings.helpBarPosition = .pointer
        dependencies.settings.trailColor = .rgb(0xFF8800)
        dependencies.settings.directionTolerance = 33
        let host = NSHostingController(rootView: AppearanceSettingsPane(settings: dependencies.settings))
        #expect(host.view.fittingSize.height > 0)
        // Rendering must not change what is stored.
        #expect(dependencies.settings.directionTolerance == 33)
        #expect(dependencies.settings.trailColor == .rgb(0xFF8800))
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(AppearanceSettingsPane.liquidGlassTitle == "Use Liquid Glass")
            #expect(AppearanceSettingsPane.durationText(seconds: 1) == "Help bar: 1 second")
            #expect(AppearanceSettingsPane.durationText(seconds: 4) == "Help bar: 4 seconds")
            #expect(OverlaySettingsText.presetTitle(.bottomCenter) == "Bottom Center")
            #expect(OverlaySettingsText.trailWidthText(4) == "Line width: 4 px")
            #expect(OverlaySettingsText.trailSectionTitle == "Line")
            #expect(OverlaySettingsText.recognitionSectionTitle == "Recognition")
            #expect(OverlaySettingsText.customPositionTitle == "Custom Position")
            #expect(OverlaySettingsText.colorTitle == "Color")
            #expect(OverlaySettingsText.toleranceTitle == "Tolerance")
            #expect(OverlaySettingsText.toleranceSubtitle.hasPrefix("Distance the mouse has to travel"))
            #expect(OverlaySettingsText.presetTitle(.center) == "Center")
            #expect(OverlaySettingsText.presetTitle(.topCenter) == "Top Center")
            #expect(OverlaySettingsText.presetTitle(.topLeft) == "Top Left")
            #expect(OverlaySettingsText.presetTitle(.topRight) == "Top Right")
            #expect(OverlaySettingsText.presetTitle(.bottomLeft) == "Bottom Left")
            #expect(OverlaySettingsText.presetTitle(.bottomRight) == "Bottom Right")
            #expect(OverlaySettingsText.presetTitle(.pointer) == "At Pointer")
            #expect(OverlaySettingsText.stepTitle(.low) == "low")
            #expect(OverlaySettingsText.stepTitle(.medium) == "medium")
            #expect(OverlaySettingsText.stepTitle(.high) == "high")
            #expect(OverlaySettingsText.toleranceText(points: 20) == "20 px (medium)")
            #expect(OverlaySettingsText.toleranceText(points: 25) == "25 px")
        }
    }
}
