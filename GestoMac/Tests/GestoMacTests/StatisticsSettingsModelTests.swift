import Foundation
import GestoCore
import Testing

/// Records that a closure ran.
@MainActor
private final class CallFlag {
    private(set) var isSet = false

    func set() {
        isSet = true
    }
}

/// The error the delete double throws.
private struct DeleteFailure: Error {}

/// Store double whose delete fails; everything else is empty.
private struct DeleteFailingStore: UsageStore {
    func merge(_ increments: [UsageKey: Int]) throws {}
    func load(year: Int) throws -> UsageYear { UsageYear(year: year) }
    func years() throws -> [Int] { [] }
    func earliestDay() throws -> UsageDay? { nil }
    func deleteAll() throws { throw DeleteFailure() }
    func removeStoredSites() throws {}
}

/// Timer that never fires.
@MainActor
private final class NoFlushTimer: UsageFlushTimer {
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {}
    func cancel() {}
}

@MainActor
@Suite("StatisticsSettingsModel")
struct StatisticsSettingsModelTests {
    @Test("a successful delete ends in deleted and calls onDeleted once")
    func deleteSuccessSetsDeletedAndCallsOnDeleted() async {
        let deleted = CallFlag()
        let model = StatisticsSettingsModel(delete: {}, onDeleted: { deleted.set() })
        await model.confirmDelete()
        #expect(model.deleteState == .deleted)
        #expect(deleted.isSet)
    }

    @Test("a failed delete ends in failed and does not call onDeleted")
    func deleteFailureSetsFailed() async {
        let deleted = CallFlag()
        let model = StatisticsSettingsModel(delete: { throw DeleteFailure() }, onDeleted: { deleted.set() })
        await model.confirmDelete()
        #expect(model.deleteState == .failed)
        #expect(!deleted.isSet)
    }

    @Test("a delete that fails in the recorder ends the section in failed")
    func recorderDeleteFailureEndsInFailed() async {
        let recorder = UsageRecorder(
            store: DeleteFailingStore(),
            timer: NoFlushTimer(),
            calendar: Calendar(identifier: .gregorian),
            now: { Date() },
            context: { UsageContext(bundleIdentifier: nil) },
            isEnabled: true
        )
        let model = StatisticsSettingsModel(delete: { try await recorder.deleteAll() }, onDeleted: {})
        await model.confirmDelete()
        #expect(model.deleteState == .failed)
    }

    @Test("while the delete runs the state is deleting")
    func deletingStateWhileRunning() async {
        var resume: CheckedContinuation<Void, Never>?
        let model = StatisticsSettingsModel(delete: { await withCheckedContinuation { resume = $0 } }, onDeleted: {})
        let task = Task { await model.confirmDelete() }
        for _ in 0..<2000 where resume == nil {
            await Task.yield()
        }
        #expect(model.deleteState == .deleting)
        resume?.resume()
        await task.value
        #expect(model.deleteState == .deleted)
    }

    @Test("the status text shows only the outcome of a delete")
    func statusTexts() {
        #expect(StatisticsSettingsModel.statusText(for: .idle) == nil)
        #expect(StatisticsSettingsModel.statusText(for: .deleting) == nil)
        #expect(StatisticsSettingsModel.statusText(for: .deleted) == StatisticsSettingsModel.deletedText)
        #expect(StatisticsSettingsModel.statusText(for: .failed) == StatisticsSettingsModel.failedText)
    }

    @Test("the statistics switch persists through the settings store")
    func collectsStatisticsPersists() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.collectsStatistics)
        model.collectsStatistics = false
        let reloaded = SettingsModel(store: SettingsStore(storage: storage))
        #expect(!reloaded.collectsStatistics)
    }

    @Test("the section texts are German and non-empty")
    func textsAreGerman() {
        #expect(StatisticsSettingsModel.sectionTitle == "Statistik")
        #expect(StatisticsSettingsModel.toggleTitle == "Statistik erfassen")
        #expect(StatisticsSettingsModel.deleteTitle == "Statistik löschen …")
        // The hint names what is stored, so the switch is an informed choice.
        for word in ["Geste", "Aktion", "App", "keine Domains", "nichts verlässt den Mac", "Wrapped"] {
            #expect(StatisticsSettingsModel.toggleHint.contains(word), "the hint should mention \(word)")
        }
        #expect(!StatisticsSettingsModel.toggleHint.contains("Gesperrt"))
        for text in [
            StatisticsSettingsModel.toggleHint,
            StatisticsSettingsModel.deleteConfirmTitle,
            StatisticsSettingsModel.deleteConfirmMessage,
            StatisticsSettingsModel.deleteConfirmButton,
            StatisticsSettingsModel.deletedText,
            StatisticsSettingsModel.failedText,
        ] {
            #expect(!text.isEmpty)
        }
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(StatisticsSettingsModel.sectionTitle == "Statistics")
            #expect(StatisticsSettingsModel.toggleTitle == "Collect statistics")
            #expect(StatisticsSettingsModel.deleteConfirmButton == "Delete")
            #expect(StatisticsSettingsModel.statusText(for: .deleted) == "Statistics deleted.")
            #expect(StatisticsSettingsModel.statusText(for: .failed) == "The statistics could not be deleted.")
        }
    }
}
