import Foundation
import GestoCore
import Testing

/// The UserDefaults keys and stored values that macOS releases have written (issue #271). Changing a key
/// or its format would lose the user's settings after an update, so the literals are pinned here.
@MainActor
@Suite("UserDefaults contract (issue #271)")
struct UserDefaultsContractTests {
    /// `GestoMac/Tests/GestoMacTests/<file>` → repository root → `GestoCore/…/settings`.
    static var fixtureDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/settings")
    }

    /// A private defaults suite, so the tests never touch the real settings; removed again.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "UserDefaultsContractTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test("The stored keys keep their names")
    func defaultsKeysAreStable() {
        #expect(UserDefaultsSettingsStorage.key == "settings")
        #expect(PermissionOnboarding.firstLaunchCompletedKey == "firstLaunchCompleted")
        #expect(TutorialOnboarding.finishedKey == "tutorialFinished")
        #expect(LegacyDefaultsMigration.accessibilityPromptShownKey == "accessibilityPromptShown")
        #expect(LegacyDefaultsMigration.markerKey == "legacyDefaultsMigrated")
        #expect(UserDefaultsReleaseNotesStore.lastSeenKey == "releaseNotesLastSeenVersion")
        #expect(WrappedCoordinator.stateKey == "wrappedNotificationState")
    }

    @Test("The store reads settings written by historical releases", arguments: ["settings-v0.0.4.json", "settings-v0.7.0.json"])
    func storeReadsHistoricalSettings(_ name: String) throws {
        let data = try Data(contentsOf: Self.fixtureDirectory.appendingPathComponent(name))
        try withDefaults { defaults in
            defaults.set(data, forKey: UserDefaultsSettingsStorage.key)
            let store = SettingsStore(storage: UserDefaultsSettingsStorage(defaults: defaults))
            #expect(store.settings == GestoSettings.decoded(from: data))
        }
    }

    @Test("A language stored by release 0.7.0 is read as English")
    func storedLanguageIsEnglishForV070() throws {
        let data = try Data(contentsOf: Self.fixtureDirectory.appendingPathComponent("settings-v0.7.0.json"))
        try withDefaults { defaults in
            defaults.set(data, forKey: UserDefaultsSettingsStorage.key)
            #expect(MacLanguage.storedPreference(defaults: defaults) == .english)
        }
    }
}
