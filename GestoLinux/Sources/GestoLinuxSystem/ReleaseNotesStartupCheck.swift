#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit

/// The daemon's decision after the agent is ready (issue #243): which release notes to show, if any.
/// It reads the version file and checks whether an earlier installation left traces behind.
public enum ReleaseNotesStartupCheck {
    /// `priorInstallationPaths` are the files whose existence means "Gesto ran before" (settings file, autostart entry).
    public static func selection(
        versionFileText: String?,
        store: some ReleaseNotesSeenVersionStore,
        priorInstallationPaths: [String],
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> ReleaseNotesSelection? {
        ReleaseNotesLaunchPolicy.run(
            current: LinuxPaths.releaseVersion(fileText: versionFileText),
            hasPriorInstallation: priorInstallationPaths.contains(where: fileExists),
            store: store
        )
    }
}
#endif
