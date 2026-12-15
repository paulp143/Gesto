import GestoCore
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

    static var sectionTitle: String { Localization.text(de: "Statistik", en: "Statistics") }
    static let sectionSymbol = "chart.bar"
    static var toggleTitle: String { Localization.text(de: "Statistik erfassen", en: "Collect statistics") }
    static var toggleHint: String {
        Localization.text(
            de: "Zählt auf diesem Mac pro Tag, welche Geste welche Aktion in welcher App auslöst, auch gestartete Apps. Solange in „Gesperrt“ etwas eingetragen ist, zählt Gesto auch die Domain der Seite, auf der du die Geste nutzt, soweit sie lesbar ist, auch in privaten Fenstern. Keine Uhrzeiten, keine Adressen, nichts verlässt den Mac. Grundlage für dein Gesto Wrapped.",
            en: "Counts per day on this Mac which gesture triggers which action in which app, including launched apps. As long as anything is listed under Blocked, Gesto also counts the domain of the page where you use the gesture, where it can be read, including in private windows. No times, no addresses, nothing leaves the Mac. The basis for your Gesto Wrapped."
        )
    }
    static var deleteTitle: String { Localization.text(de: "Statistik löschen …", en: "Delete Statistics …") }
    static var deleteConfirmTitle: String { Localization.text(de: "Statistik löschen?", en: "Delete statistics?") }
    static var deleteConfirmMessage: String {
        Localization.text(
            de: "Alle gespeicherten Zählungen werden gelöscht. Das lässt sich nicht rückgängig machen.",
            en: "All stored counts will be deleted. This cannot be undone."
        )
    }
    static var deleteConfirmButton: String { Localization.text(de: "Löschen", en: "Delete") }
    static var deletedText: String { Localization.text(de: "Statistik gelöscht.", en: "Statistics deleted.") }
    static var failedText: String {
        Localization.text(de: "Die Statistik konnte nicht gelöscht werden.", en: "The statistics could not be deleted.")
    }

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
