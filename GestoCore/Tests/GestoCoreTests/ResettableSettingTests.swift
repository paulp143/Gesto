import Foundation
import Testing
@testable import GestoCore

/// In-memory storage that counts saves (issue #95).
@MainActor
private final class CountingSettingsStorage: SettingsStorage {
    var data: Data?
    private(set) var saveCount = 0

    func loadSettingsData() -> Data? { data }

    func saveSettingsData(_ data: Data) {
        saveCount += 1
        self.data = data
    }
}

@Suite("ResettableSetting")
struct ResettableSettingTests {
    @Test("default settings modify no setting")
    func defaultIsNotModified() {
        for setting in ResettableSetting.allCases {
            #expect(setting.isModified(in: .default) == false)
        }
    }

    @Test("gesturesEnabled change marks only its case")
    func gesturesEnabledMarksOnlyItsCase() {
        var settings = GestoSettings.default
        settings.gesturesEnabled = false
        #expect(ResettableSetting.gesturesEnabled.isModified(in: settings))
        #expect(ResettableSetting.helpBar.isModified(in: settings) == false)
        #expect(ResettableSetting.liquidGlass.isModified(in: settings) == false)
    }

    @Test("help bar activation change marks helpBar")
    func helpBarActivationMarksHelpBar() {
        var settings = GestoSettings.default
        settings.showsHelpBarOnActivation = false
        #expect(ResettableSetting.helpBar.isModified(in: settings))
        #expect(ResettableSetting.gesturesEnabled.isModified(in: settings) == false)
    }

    @Test("help bar duration change marks helpBar")
    func helpBarDurationMarksHelpBar() {
        var settings = GestoSettings.default
        settings.setHelpBarDuration(seconds: 9)
        #expect(ResettableSetting.helpBar.isModified(in: settings))
        #expect(ResettableSetting.liquidGlass.isModified(in: settings) == false)
    }

    @Test("liquid glass change marks only its case")
    func liquidGlassMarksOnlyItsCase() {
        var settings = GestoSettings.default
        settings.liquidGlassEnabled = false
        #expect(ResettableSetting.liquidGlass.isModified(in: settings))
        #expect(ResettableSetting.helpBar.isModified(in: settings) == false)
        #expect(ResettableSetting.gesturesEnabled.isModified(in: settings) == false)
    }

    @Test("update check change marks only its case")
    func updateCheckMarksOnlyItsCase() {
        var settings = GestoSettings.default
        settings.checksForUpdates = true
        #expect(ResettableSetting.updateCheck.isModified(in: settings))
        #expect(ResettableSetting.gesturesEnabled.isModified(in: settings) == false)
        #expect(ResettableSetting.helpBar.isModified(in: settings) == false)
        #expect(ResettableSetting.liquidGlass.isModified(in: settings) == false)
    }

    @Test("update check reset keeps other fields")
    func updateCheckResetKeepsOtherFields() {
        var settings = GestoSettings.default
        settings.checksForUpdates = true
        settings.liquidGlassEnabled = false
        ResettableSetting.updateCheck.reset(in: &settings)
        #expect(settings.checksForUpdates == false)
        #expect(settings.liquidGlassEnabled == false)
        #expect(ResettableSetting.updateCheck.isModified(in: settings) == false)
    }

    @Test("help bar reset restores both fields")
    func helpBarResetRestoresBothFields() {
        var settings = GestoSettings.default
        settings.showsHelpBarOnActivation = false
        settings.setHelpBarDuration(seconds: 9)
        ResettableSetting.helpBar.reset(in: &settings)
        #expect(settings.showsHelpBarOnActivation == GestoSettings.default.showsHelpBarOnActivation)
        #expect(settings.helpBarDurationSeconds == GestoSettings.default.helpBarDurationSeconds)
        #expect(ResettableSetting.helpBar.isModified(in: settings) == false)
    }

    @Test("reset keeps other fields")
    func resetKeepsOtherFields() {
        var settings = GestoSettings.default
        settings.gesturesEnabled = false
        settings.liquidGlassEnabled = false
        settings.disabledActions = [.back]
        settings.showsHelpBarOnActivation = false
        ResettableSetting.helpBar.reset(in: &settings)
        #expect(settings.gesturesEnabled == false)
        #expect(settings.liquidGlassEnabled == false)
        #expect(settings.disabledActions == [.back])
    }

    @Test("reset is idempotent")
    func resetIsIdempotent() {
        var settings = GestoSettings.default
        settings.liquidGlassEnabled = false
        ResettableSetting.liquidGlass.reset(in: &settings)
        let once = settings
        ResettableSetting.liquidGlass.reset(in: &settings)
        #expect(settings == once)
    }

    @Test("all cases in display order")
    func allCasesOrder() {
        // Issue #177 appended the overlay settings; issue #214 added statistics after the update check;
        // issue #229 appended the search menu; issue #260 appended the gesture trigger; issue #306 the trail effects;
        // issue #376 the second trigger after the first.
        #expect(ResettableSetting.allCases == [
            .gesturesEnabled, .helpBar, .liquidGlass, .updateCheck, .statistics,
            .hudPosition, .helpBarPosition, .trailWidth, .trailColor, .directionTolerance, .searchMenu, .gestureTrigger, .secondGestureTrigger,
            .trailEffects,
        ])
    }

    @Test("search menu is modified by a changed list, and reset restores the default list")
    func searchMenuModifiedAndReset() {
        var settings = GestoSettings.default
        #expect(!ResettableSetting.searchMenu.isModified(in: settings))
        settings.setSearchMenuEntry(id: "google", enabled: false)
        #expect(ResettableSetting.searchMenu.isModified(in: settings))
        ResettableSetting.searchMenu.reset(in: &settings)
        #expect(!ResettableSetting.searchMenu.isModified(in: settings))
        #expect(settings.searchMenuEntries == SearchMenuEntry.defaults)
    }

    @Test("statistics is modified only when collection is off, and reset turns it back on")
    func statisticsModifiedAndReset() {
        var settings = GestoSettings.default
        #expect(!ResettableSetting.statistics.isModified(in: settings))
        settings.collectsStatistics = false
        #expect(ResettableSetting.statistics.isModified(in: settings))
        ResettableSetting.statistics.reset(in: &settings)
        #expect(settings.collectsStatistics == true)
        #expect(!ResettableSetting.statistics.isModified(in: settings))
    }

    @Test("resetting a default setting does not write")
    @MainActor
    func resetOnDefaultDoesNotWrite() {
        let storage = CountingSettingsStorage()
        let store = SettingsStore(storage: storage)
        store.update { ResettableSetting.helpBar.reset(in: &$0) }
        #expect(storage.saveCount == 0)
    }

    // MARK: Overlay settings (issue #177)

    /// `settings` with every overlay field changed, so each case has something to reset.
    private func allOverlayFieldsChanged() -> GestoSettings {
        var settings = GestoSettings.default
        settings.hudPosition = .pointer
        settings.helpBarPosition = .pointer
        settings.setTrailWidth(9)
        settings.setTrailColor(.rgb(0xFF0000))
        settings.setDirectionTolerance(40)
        return settings
    }

    @Test("each overlay case is modified by its own field only")
    func overlayCasesMarkOnlyTheirOwnField() {
        var hud = GestoSettings.default
        hud.hudPosition = .pointer
        var bar = GestoSettings.default
        bar.helpBarPosition = .pointer
        var width = GestoSettings.default
        width.setTrailWidth(9)
        var color = GestoSettings.default
        color.setTrailColor(.rgb(0xFF0000))
        var tolerance = GestoSettings.default
        tolerance.setDirectionTolerance(40)

        let overlay: [ResettableSetting] = [.hudPosition, .helpBarPosition, .trailWidth, .trailColor, .directionTolerance]
        let expectations: [(GestoSettings, [ResettableSetting])] = [
            (hud, [.hudPosition]), (bar, [.helpBarPosition]), (width, [.trailWidth]), (color, [.trailColor]),
            (tolerance, [.directionTolerance]),
        ]
        for (settings, modified) in expectations {
            for setting in overlay {
                #expect(setting.isModified(in: settings) == modified.contains(setting), "\(setting)")
            }
            #expect(ResettableSetting.helpBar.isModified(in: settings) == false)
        }
    }

    @Test("resetting an overlay case restores only its own fields")
    func overlayResetRestoresOnlyItsFields() {
        var settings = allOverlayFieldsChanged()
        ResettableSetting.trailColor.reset(in: &settings)
        #expect(settings.trailStyle.color == .accent)
        #expect(settings.trailStyle.width == 9)

        ResettableSetting.trailWidth.reset(in: &settings)
        #expect(settings.trailStyle == .default)
        #expect(settings.hudPosition == .pointer)
        #expect(settings.helpBarPosition == .pointer)
        #expect(settings.directionTolerance == 40)

        ResettableSetting.hudPosition.reset(in: &settings)
        #expect(settings.hudPosition == .bottomCenter)
        #expect(settings.helpBarPosition == .pointer)

        ResettableSetting.helpBarPosition.reset(in: &settings)
        #expect(settings.helpBarPosition == .bottomCenter)
        #expect(settings.directionTolerance == 40)

        ResettableSetting.directionTolerance.reset(in: &settings)
        #expect(settings == .default)
    }

    @Test("resetting the trail width keeps the colour")
    func trailWidthResetKeepsTheColor() {
        var settings = allOverlayFieldsChanged()
        ResettableSetting.trailWidth.reset(in: &settings)
        #expect(settings.trailStyle.width == TrailStyle.defaultWidth)
        #expect(settings.trailStyle.color == .rgb(0xFF0000))
    }

    @Test("resetting an overlay case is idempotent")
    func overlayResetIsIdempotent() {
        for setting in [ResettableSetting.hudPosition, .helpBarPosition, .trailWidth, .trailColor, .directionTolerance] {
            var settings = allOverlayFieldsChanged()
            setting.reset(in: &settings)
            let once = settings
            setting.reset(in: &settings)
            #expect(settings == once, "\(setting)")
        }
    }

    @Test("trail effects reset touches only the effects")
    func trailEffectsResetTouchesOnlyEffects() {
        var settings = GestoSettings.default
        settings.trailEffects = TrailEffects(showsArrow: false)
        settings.setTrailWidth(9)
        #expect(ResettableSetting.trailEffects.isModified(in: settings))
        ResettableSetting.trailEffects.reset(in: &settings)
        #expect(settings.trailEffects == .default)
        #expect(settings.trailStyle.width == 9)
        #expect(!ResettableSetting.trailEffects.isModified(in: settings))
    }
}
