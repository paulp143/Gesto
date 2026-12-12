#if os(Linux)
import Foundation
import GestoCore
import Testing
@testable import GestoLinuxSystem

/// In-memory store for the startup decision.
final class MemoryReleaseNotesStore: ReleaseNotesSeenVersionStore {
    var stored: ReleaseVersion?
    init(stored: ReleaseVersion? = nil) { self.stored = stored }
    func loadLastSeen() -> ReleaseVersion? { stored }
    @discardableResult
    func saveLastSeen(_ version: ReleaseVersion) -> Bool {
        stored = version
        return true
    }
}

@Suite("Release notes startup check (issue #243)")
struct ReleaseNotesStartupCheckTests {
    private func version(_ string: String) throws -> ReleaseVersion {
        try #require(ReleaseVersion(string))
    }

    @Test func firstInstallStoresSilently() throws {
        let current = try version("0.1.2")
        let store = MemoryReleaseNotesStore()
        let selection = ReleaseNotesStartupCheck.selection(
            versionFileText: "0.1.2\n", store: store, priorInstallationPaths: [], fileExists: { _ in false }
        )
        #expect(selection == nil)
        #expect(store.stored == current)
    }

    @Test func earlierInstallationShowsOnlyCurrentSection() throws {
        let current = try version("0.1.2")
        let store = MemoryReleaseNotesStore()
        let selection = ReleaseNotesStartupCheck.selection(
            versionFileText: "0.1.2", store: store,
            priorInstallationPaths: ["/cfg/settings.json"], fileExists: { $0 == "/cfg/settings.json" }
        )
        #expect(selection == .only(current))
    }

    @Test func upgradeShowsNewerSections() throws {
        let previous = try version("0.0.5")
        let current = try version("0.1.2")
        let store = MemoryReleaseNotesStore(stored: previous)
        let selection = ReleaseNotesStartupCheck.selection(
            versionFileText: "0.1.2", store: store, priorInstallationPaths: ["/cfg/settings.json"], fileExists: { _ in true }
        )
        #expect(selection == .newer(than: previous, upTo: current))
        #expect(store.stored == current)
    }

    @Test func sameVersionShowsNothing() throws {
        let current = try version("0.1.2")
        let store = MemoryReleaseNotesStore(stored: current)
        let selection = ReleaseNotesStartupCheck.selection(
            versionFileText: "0.1.2", store: store, priorInstallationPaths: ["/cfg/settings.json"], fileExists: { _ in true }
        )
        #expect(selection == nil)
    }

    @Test func missingVersionFileShowsAndStoresNothing() throws {
        let previous = try version("0.0.5")
        let store = MemoryReleaseNotesStore(stored: previous)
        let selection = ReleaseNotesStartupCheck.selection(
            versionFileText: nil, store: store, priorInstallationPaths: ["/cfg/settings.json"], fileExists: { _ in true }
        )
        #expect(selection == nil)
        #expect(store.stored == previous)
    }
}
#endif
