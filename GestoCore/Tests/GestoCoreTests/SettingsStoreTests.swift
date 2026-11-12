import Foundation
import Testing
@testable import GestoCore

/// In-memory storage that counts loads and saves.
@MainActor
private final class InMemorySettingsStorage: SettingsStorage {
    var data: Data?
    private(set) var saveCount = 0
    private(set) var loadCount = 0

    init(data: Data? = nil) {
        self.data = data
    }

    func loadSettingsData() -> Data? {
        loadCount += 1
        return data
    }

    func saveSettingsData(_ data: Data) {
        saveCount += 1
        self.data = data
    }
}

/// Collects `onChange` values. A reference type avoids capturing a mutable local.
@MainActor
private final class SettingsRecorder {
    var values: [GestoSettings] = []
    var saveCountsAtCallback: [Int] = []
}

private func json(_ string: String) -> Data {
    Data(string.utf8)
}

@Suite("SettingsStore")
@MainActor
struct SettingsStoreTests {
    @Test("empty storage loads defaults without writing")
    func emptyStorageLoadsDefaults() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        #expect(store.settings == .default)
        #expect(storage.saveCount == 0)
        #expect(storage.loadCount == 1)
    }

    @Test("loads the stored value")
    func loadsStoredValue() {
        let store = SettingsStore(storage: InMemorySettingsStorage(data: json(#"{"gesturesEnabled":false}"#)))
        #expect(store.settings.gesturesEnabled == false)
    }

    @Test("invalid storage loads defaults and is not overwritten")
    func invalidStorageLoadsDefaultsWithoutOverwriting() {
        let garbage = json("garbage")
        let storage = InMemorySettingsStorage(data: garbage)
        let store = SettingsStore(storage: storage)
        #expect(store.settings == .default)
        #expect(storage.saveCount == 0)
        #expect(storage.data == garbage)
    }

    @Test("update applies immediately and persists")
    func updateAppliesImmediatelyAndPersists() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        store.update { $0.gesturesEnabled = false }
        #expect(store.settings.gesturesEnabled == false)
        #expect(storage.saveCount == 1)
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("update fires onChange once with the new value, after saving")
    func updateFiresOnChangeAfterSave() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        let recorder = SettingsRecorder()
        store.onChange = { settings in
            recorder.values.append(settings)
            recorder.saveCountsAtCallback.append(storage.saveCount)
        }
        store.update { $0.gesturesEnabled = false }
        #expect(recorder.values == [GestoSettings(gesturesEnabled: false)])
        #expect(recorder.saveCountsAtCallback == [1])
    }

    @Test("unchanged update neither writes nor fires")
    func unchangedUpdateDoesNothing() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        let recorder = SettingsRecorder()
        store.onChange = { recorder.values.append($0) }
        store.update { $0.gesturesEnabled = true }
        #expect(storage.saveCount == 0)
        #expect(recorder.values.isEmpty)
    }

    @Test("a new store reads the previous write (survives restart)")
    func newStoreReadsPreviousWrite() {
        let storage = InMemorySettingsStorage()
        SettingsStore(storage: storage).update { $0.gesturesEnabled = false }
        #expect(SettingsStore(storage: storage).settings.gesturesEnabled == false)
    }

    @Test("update after invalid data writes a valid value")
    func updateAfterInvalidDataWritesValidValue() {
        let storage = InMemorySettingsStorage(data: json("garbage"))
        let store = SettingsStore(storage: storage)
        store.update { $0.gesturesEnabled = false }
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("storage is read only once")
    func loadReadsStorageOnlyOnce() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        _ = store.settings
        _ = store.settings
        _ = store.settings
        store.update { $0.gesturesEnabled = false }
        #expect(storage.loadCount == 1)
    }
}
