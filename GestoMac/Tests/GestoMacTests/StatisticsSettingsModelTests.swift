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
}
