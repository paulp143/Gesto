import Observation

/// The "Statistik" section of the general pane (issues #214, #215). The switch lives in `SettingsModel`;
/// this model runs the delete and keeps its outcome for the status line.
@MainActor
@Observable
final class StatisticsSettingsModel {
    enum DeleteState: Equatable {
        case idle
        case deleting
        case deleted
        case failed
    }

    static let sectionTitle = "Statistik"
    static let sectionSymbol = "chart.bar"
    static let toggleTitle = "Statistik erfassen"
    static let toggleHint = "Zählt auf diesem Mac, welche Gesten du in welchen Apps nutzt, für dein Gesto Wrapped am 1. Dezember. Nichts verlässt den Mac."
    static let deleteTitle = "Statistik löschen …"
    static let deleteConfirmTitle = "Statistik löschen?"
    static let deleteConfirmMessage = "Alle gespeicherten Zählungen werden gelöscht. Das lässt sich nicht rückgängig machen."
    static let deleteConfirmButton = "Löschen"
    static let deletedText = "Statistik gelöscht."
    static let failedText = "Die Statistik konnte nicht gelöscht werden."

    private(set) var deleteState: DeleteState = .idle
    private let delete: @MainActor () async throws -> Void
    private let onDeleted: @MainActor () -> Void

    /// `delete` removes the statistics after the user confirmed; `onDeleted` runs only after success.
    init(delete: @escaping @MainActor () async throws -> Void, onDeleted: @escaping @MainActor () -> Void) {
        self.delete = delete
        self.onDeleted = onDeleted
    }

    func confirmDelete() async {
        deleteState = .deleting
        do {
            try await delete()
            deleteState = .deleted
            onDeleted()
        } catch {
            deleteState = .failed
        }
    }

    /// The status line under the delete button; `nil` while idle or running.
    static func statusText(for state: DeleteState) -> String? {
        switch state {
        case .idle, .deleting: nil
        case .deleted: deletedText
        case .failed: failedText
        }
    }
}
