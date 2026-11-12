import Foundation
import GestoCore
import Testing

/// Collects forwarded settings.
@MainActor
private final class ModelChangeRecorder {
    var values: [GestoSettings] = []
}

@MainActor
@Suite("SettingsModel")
struct SettingsModelTests {
    @Test("mirrors the initial store value")
    func mirrorsInitialStoreValue() {
        let storage = InMemorySettingsStorage(data: Data(#"{"gesturesEnabled":false}"#.utf8))
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.gesturesEnabled == false)
    }

    @Test("writing persists and mirrors")
    func writingPersistsAndMirrors() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.gesturesEnabled = false
        #expect(model.settings.gesturesEnabled == false)
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("onChange forwards effective changes only")
    func onChangeForwardsEffectiveChangesOnly() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.gesturesEnabled = false
        model.gesturesEnabled = false
        #expect(recorder.values == [GestoSettings(gesturesEnabled: false)])
    }

    @Test("the model is not retained through the store")
    func modelIsNotRetainedThroughStore() {
        let store = SettingsStore(storage: InMemorySettingsStorage())
        weak var weakModel: SettingsModel?
        do {
            let model = SettingsModel(store: store)
            weakModel = model
        }
        #expect(weakModel == nil)
    }
}
