import Foundation
import GestoCore
import Testing

@MainActor
@Suite("UserDefaults settings storage")
struct UserDefaultsSettingsStorageTests {
    @Test("empty defaults load nil")
    func emptyDefaultsLoadNil() {
        withTestDefaults { defaults in
            #expect(UserDefaultsSettingsStorage(defaults: defaults).loadSettingsData() == nil)
        }
    }

    @Test("save then load round-trips")
    func saveThenLoadRoundTrip() {
        withTestDefaults { defaults in
            let storage = UserDefaultsSettingsStorage(defaults: defaults)
            let data = Data(#"{"gesturesEnabled":false}"#.utf8)
            storage.saveSettingsData(data)
            #expect(storage.loadSettingsData() == data)
        }
    }

    @Test("uses the settings key")
    func usesSettingsKey() {
        withTestDefaults { defaults in
            let data = Data("x".utf8)
            UserDefaultsSettingsStorage(defaults: defaults).saveSettingsData(data)
            #expect(defaults.data(forKey: "settings") == data)
        }
    }

    @Test("a non-data value loads nil")
    func nonDataValueLoadsNil() {
        withTestDefaults { defaults in
            defaults.set("x", forKey: "settings")
            #expect(UserDefaultsSettingsStorage(defaults: defaults).loadSettingsData() == nil)
        }
    }

    @Test("a store over UserDefaults survives a new instance")
    func storeSurvivesNewInstance() {
        withTestDefaults { defaults in
            SettingsStore(storage: UserDefaultsSettingsStorage(defaults: defaults))
                .update { $0.gesturesEnabled = false }
            let reloaded = SettingsStore(storage: UserDefaultsSettingsStorage(defaults: defaults))
            #expect(reloaded.settings.gesturesEnabled == false)
        }
    }
}
