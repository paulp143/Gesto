import Foundation
import Testing
@testable import Gesto

@Suite("LegacyDefaultsMigration")
struct LegacyDefaultsMigrationTests {
    private let legacy = "test.legacy.\(UUID().uuidString)"
    private let current = "test.current.\(UUID().uuidString)"

    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: current)!
    }

    private func seedLegacy(_ values: [String: Any]) {
        UserDefaults.standard.setPersistentDomain(values, forName: legacy)
    }

    private func cleanUp() {
        UserDefaults.standard.removePersistentDomain(forName: legacy)
        UserDefaults.standard.removePersistentDomain(forName: current)
    }

    @Test func copiesLegacyValuesOnce() {
        defer { cleanUp() }
        seedLegacy(["settings": Data([1, 2, 3]), "flag": true])
        let defaults = makeDefaults()

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 2)
        #expect(defaults.data(forKey: "settings") == Data([1, 2, 3]))
        #expect(defaults.bool(forKey: "flag"))
        #expect(defaults.bool(forKey: LegacyDefaultsMigration.markerKey))
    }

    @Test func doesNotCopyThePermissionPromptFlag() {
        defer { cleanUp() }
        seedLegacy([LegacyDefaultsMigration.accessibilityPromptShownKey: true, "settings": Data([1])])
        let defaults = makeDefaults()

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 1)
        #expect(!defaults.bool(forKey: LegacyDefaultsMigration.accessibilityPromptShownKey))
        #expect(defaults.data(forKey: "settings") == Data([1]))
    }

    @Test func keepsExistingValues() {
        defer { cleanUp() }
        seedLegacy(["settings": Data([1]), "other": "old"])
        let defaults = makeDefaults()
        defaults.set(Data([9]), forKey: "settings")

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 1)
        #expect(defaults.data(forKey: "settings") == Data([9]))
        #expect(defaults.string(forKey: "other") == "old")
    }

    @Test func secondRunDoesNothing() {
        defer { cleanUp() }
        seedLegacy(["a": 1])
        let defaults = makeDefaults()
        LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy)
        defaults.removeObject(forKey: "a")

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 0)
        #expect(defaults.object(forKey: "a") == nil)
    }

    @Test func missingLegacyDomainIsNoOp() {
        defer { cleanUp() }
        let defaults = makeDefaults()

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 0)
        #expect(defaults.bool(forKey: LegacyDefaultsMigration.markerKey))
    }

    @Test func legacyDomainAppearingLaterIsNotImported() {
        defer { cleanUp() }
        let defaults = makeDefaults()
        LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy)
        seedLegacy(["settings": Data([1])])

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 0)
        #expect(defaults.data(forKey: "settings") == nil)
    }

    @Test func partialOverlapKeepsFalsyExistingValues() {
        defer { cleanUp() }
        seedLegacy(["flag": true, "settings": Data([1]), "name": "old"])
        let defaults = makeDefaults()
        defaults.set(false, forKey: "flag")
        defaults.set("", forKey: "name")

        #expect(LegacyDefaultsMigration.run(defaults: defaults, legacyDomain: legacy) == 1)
        #expect(!defaults.bool(forKey: "flag"))
        #expect(defaults.string(forKey: "name") == "")
        #expect(defaults.data(forKey: "settings") == Data([1]))
    }
}
