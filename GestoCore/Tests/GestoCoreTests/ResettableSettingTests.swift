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
        #expect(ResettableSetting.allCases == [.gesturesEnabled, .helpBar, .liquidGlass, .updateCheck])
    }

    @Test("resetting a default setting does not write")
    @MainActor
    func resetOnDefaultDoesNotWrite() {
        let storage = CountingSettingsStorage()
        let store = SettingsStore(storage: storage)
        store.update { ResettableSetting.helpBar.reset(in: &$0) }
        #expect(storage.saveCount == 0)
    }
}
