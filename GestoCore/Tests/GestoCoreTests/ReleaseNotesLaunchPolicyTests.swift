import Testing
@testable import GestoCore

/// In-memory store that counts writes (issue #241).
final class FakeReleaseNotesStore: ReleaseNotesSeenVersionStore {
    var stored: ReleaseVersion?
    private(set) var saveCount = 0

    init(stored: ReleaseVersion? = nil) {
        self.stored = stored
    }

    func loadLastSeen() -> ReleaseVersion? { stored }

    @discardableResult
    func saveLastSeen(_ version: ReleaseVersion) -> Bool {
        saveCount += 1
        stored = version
        return true
    }
}

@Suite("Release notes launch policy (issue #241)")
struct ReleaseNotesLaunchPolicyTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    struct Case: CustomTestStringConvertible, Sendable {
        let name: String
        let current: String?
        let lastSeen: String?
        let hasPriorInstallation: Bool
        let expected: ReleaseNotesLaunchDecision

        var testDescription: String { name }
    }

    private static func v(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    static let cases: [Case] = [
        Case(name: "no current version: nothing", current: nil, lastSeen: nil,
             hasPriorInstallation: false, expected: .nothing),
        Case(name: "no current version with a stored one: nothing", current: nil, lastSeen: "0.0.5",
             hasPriorInstallation: true, expected: .nothing),
        Case(name: "first install stores silently", current: "0.1.2", lastSeen: nil,
             hasPriorInstallation: false, expected: .store(v("0.1.2"))),
        Case(name: "update without stored value shows only the current section", current: "0.1.2", lastSeen: nil,
             hasPriorInstallation: true, expected: .show(.only(v("0.1.2")), store: v("0.1.2"))),
        Case(name: "upgrade shows the newer sections", current: "0.1.2", lastSeen: "0.0.5",
             hasPriorInstallation: true,
             expected: .show(.newer(than: v("0.0.5"), upTo: v("0.1.2")), store: v("0.1.2"))),
        Case(name: "same version: nothing", current: "0.1.2", lastSeen: "0.1.2",
             hasPriorInstallation: true, expected: .nothing),
        Case(name: "downgrade: nothing, the higher value stays", current: "0.1.1", lastSeen: "0.1.2",
             hasPriorInstallation: true, expected: .nothing),
    ]

    @Test("The decision table", arguments: cases)
    func decisionTable(_ testCase: Case) {
        let decision = ReleaseNotesLaunchPolicy.decide(
            current: testCase.current.map(version),
            lastSeen: testCase.lastSeen.map(version),
            hasPriorInstallation: testCase.hasPriorInstallation
        )
        #expect(decision == testCase.expected)
    }

    @Test("Run stores before returning and returns the selection to show")
    func runStoresAndShows() {
        let store = FakeReleaseNotesStore(stored: version("0.0.5"))
        let selection = ReleaseNotesLaunchPolicy.run(current: version("0.1.2"), hasPriorInstallation: true, store: store)
        #expect(selection == .newer(than: version("0.0.5"), upTo: version("0.1.2")))
        #expect(store.stored == version("0.1.2"))
        #expect(store.saveCount == 1)
    }

    @Test("Run on first install stores and shows nothing")
    func runFirstInstall() {
        let store = FakeReleaseNotesStore()
        #expect(ReleaseNotesLaunchPolicy.run(current: version("0.1.2"), hasPriorInstallation: false, store: store) == nil)
        #expect(store.stored == version("0.1.2"))
        #expect(store.saveCount == 1)
    }

    @Test("Run with the same version writes nothing")
    func runSameVersionWritesNothing() {
        let store = FakeReleaseNotesStore(stored: version("0.1.2"))
        #expect(ReleaseNotesLaunchPolicy.run(current: version("0.1.2"), hasPriorInstallation: true, store: store) == nil)
        #expect(store.saveCount == 0)
    }

    @Test("Run on a downgrade writes nothing and keeps the higher value")
    func runDowngradeKeepsHigherValue() {
        let store = FakeReleaseNotesStore(stored: version("0.1.2"))
        #expect(ReleaseNotesLaunchPolicy.run(current: version("0.1.1"), hasPriorInstallation: true, store: store) == nil)
        #expect(store.stored == version("0.1.2"))
        #expect(store.saveCount == 0)
    }

    @Test("Run without a current version writes nothing")
    func runWithoutCurrentVersion() {
        let store = FakeReleaseNotesStore()
        #expect(ReleaseNotesLaunchPolicy.run(current: nil, hasPriorInstallation: false, store: store) == nil)
        #expect(store.saveCount == 0)
    }

    @Test("A failed save still returns the selection")
    func failedSaveStillShows() {
        struct FailingStore: ReleaseNotesSeenVersionStore {
            func loadLastSeen() -> ReleaseVersion? { ReleaseVersion("0.0.5") }
            func saveLastSeen(_ version: ReleaseVersion) -> Bool { false }
        }
        let selection = ReleaseNotesLaunchPolicy.run(current: version("0.1.2"), hasPriorInstallation: true, store: FailingStore())
        #expect(selection == .newer(than: version("0.0.5"), upTo: version("0.1.2")))
    }
}
