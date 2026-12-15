import Foundation
import GestoCore
import Testing

@MainActor
@Suite("LanguageSettingsModel (issue #262)")
struct LanguageSettingsModelTests {
    private struct RestartFailure: Error {}

    private func makeSettings(_ preference: LanguagePreference = .system) -> (SettingsModel, InMemorySettingsStorage) {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        if preference != .system { model.languagePreference = preference }
        return (model, storage)
    }

    @Test("The options are system, German and English in this order")
    func options() {
        #expect(LanguageSettingsModel.options == [.system, .german, .english])
    }

    @Test("At start the choice equals the launch preference and nothing needs a restart")
    func startState() {
        let (settings, _) = makeSettings(.german)
        let model = LanguageSettingsModel(settings: settings, launchPreference: .german, restart: {})
        #expect(model.preference == .german)
        #expect(model.needsRestart == false)
        #expect(model.restartFailed == false)
    }

    @Test("Choosing a language stores it at once and asks for a restart")
    func selectStoresAndAsksForRestart() {
        let (settings, storage) = makeSettings()
        let model = LanguageSettingsModel(settings: settings, launchPreference: .system, restart: {})
        model.select(.english)
        #expect(model.preference == .english)
        #expect(model.needsRestart == true)
        #expect(GestoSettings.decoded(from: storage.data).languagePreference == .english)
    }

    @Test("Going back to the launch preference needs no restart")
    func backToLaunchPreference() {
        let (settings, _) = makeSettings()
        let model = LanguageSettingsModel(settings: settings, launchPreference: .system, restart: {})
        model.select(.german)
        model.select(.system)
        #expect(model.needsRestart == false)
    }

    @Test("Restart now calls the restart once")
    func restartNow() {
        let (settings, _) = makeSettings()
        var calls = 0
        let model = LanguageSettingsModel(settings: settings, launchPreference: .system, restart: { calls += 1 })
        model.select(.english)
        model.restartNow()
        #expect(calls == 1)
        #expect(model.restartFailed == false)
    }

    @Test("A restart that throws is reported and Gesto keeps running")
    func restartFailure() {
        let (settings, _) = makeSettings()
        let model = LanguageSettingsModel(settings: settings, launchPreference: .system, restart: { throw RestartFailure() })
        model.select(.english)
        model.restartNow()
        #expect(model.restartFailed == true)
        #expect(model.needsRestart == true)
    }

    @Test("A new try clears the earlier failure")
    func retryClearsFailure() {
        let (settings, _) = makeSettings()
        var fail = true
        let model = LanguageSettingsModel(settings: settings, launchPreference: .system, restart: {
            if fail { throw RestartFailure() }
        })
        model.select(.english)
        model.restartNow()
        #expect(model.restartFailed == true)
        fail = false
        model.restartNow()
        #expect(model.restartFailed == false)
    }
}
