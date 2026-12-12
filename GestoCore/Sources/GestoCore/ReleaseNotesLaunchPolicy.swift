/// Platform storage of the last version whose release notes the user has seen (issue #240).
/// A stored text that is not a valid version counts as "nothing stored".
public protocol ReleaseNotesSeenVersionStore {
    func loadLastSeen() -> ReleaseVersion?
    @discardableResult func saveLastSeen(_ version: ReleaseVersion) -> Bool
}

/// What happens at launch: nothing, store the current version silently, or show a selection and store.
public enum ReleaseNotesLaunchDecision: Equatable, Sendable {
    case nothing
    case store(ReleaseVersion)
    case show(ReleaseNotesSelection, store: ReleaseVersion)
}

public enum ReleaseNotesLaunchPolicy {
    /// Pure decision. `hasPriorInstallation` tells an update without stored value (show the current section)
    /// from a first install (store silently).
    public static func decide(
        current: ReleaseVersion?,
        lastSeen: ReleaseVersion?,
        hasPriorInstallation: Bool
    ) -> ReleaseNotesLaunchDecision {
        guard let current else { return .nothing }
        guard let lastSeen else {
            return hasPriorInstallation
                ? .show(.only(current), store: current)
                : .store(current)
        }
        if lastSeen < current {
            return .show(.newer(than: lastSeen, upTo: current), store: current)
        }
        return .nothing
    }

    /// Reads, decides and stores before returning. Storing first means the window shows only once, even if Gesto
    /// quits while it is open. Returns what to show, or nil.
    ///
    /// Consequence: if showing the window then fails (for example the Linux settings process cannot start), the notes
    /// are not shown again on the next start. The stored version is not rolled back.
    public static func run(
        current: ReleaseVersion?,
        hasPriorInstallation: Bool,
        store: some ReleaseNotesSeenVersionStore
    ) -> ReleaseNotesSelection? {
        switch decide(current: current, lastSeen: store.loadLastSeen(), hasPriorInstallation: hasPriorInstallation) {
        case .nothing:
            return nil
        case let .store(version):
            store.saveLastSeen(version)
            return nil
        case let .show(selection, version):
            store.saveLastSeen(version)
            return selection
        }
    }
}
