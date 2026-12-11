import Foundation
import GestoCore
import Testing

@MainActor
@Suite("Release notes seen version in UserDefaults (issue #242)")
struct ReleaseNotesSeenVersionDefaultsTests {
    @Test("The storage key is spelled exactly")
    func storageKey() {
        #expect(UserDefaultsReleaseNotesStore.lastSeenKey == "releaseNotesLastSeenVersion")
    }

    @Test("A saved version is loaded again")
    func roundTrip() {
        withTestDefaults { defaults in
            let store = UserDefaultsReleaseNotesStore(defaults: defaults)
            guard let version = ReleaseVersion("0.1.2") else {
                Issue.record("test version 0.1.2 is invalid")
                return
            }
            #expect(store.loadLastSeen() == nil)
            #expect(store.saveLastSeen(version))
            #expect(store.loadLastSeen() == version)
        }
    }

    @Test("Text that is not a version counts as nothing stored")
    func invalidStoredText() {
        withTestDefaults { defaults in
            let store = UserDefaultsReleaseNotesStore(defaults: defaults)
            defaults.set("Unsinn", forKey: UserDefaultsReleaseNotesStore.lastSeenKey)
            #expect(store.loadLastSeen() == nil)
            defaults.set("v0.1.0", forKey: UserDefaultsReleaseNotesStore.lastSeenKey)
            #expect(store.loadLastSeen() == nil)
        }
    }

    @Test("A prior installation follows the first launch flag")
    func priorInstallation() {
        withTestDefaults { defaults in
            #expect(!UserDefaultsReleaseNotesStore.hasPriorInstallation(in: defaults))
            defaults.set(true, forKey: PermissionOnboarding.firstLaunchCompletedKey)
            #expect(UserDefaultsReleaseNotesStore.hasPriorInstallation(in: defaults))
        }
    }
}
