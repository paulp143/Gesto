import GestoCore

/// How `gesto-settings` is started for release notes (issue #243): `--release-notes` followed by no version (all),
/// one version (only that section) or two versions (`from` and `to`, newer than the first, up to the second).
public enum LinuxReleaseNotesLaunch {
    public static let flag = "--release-notes"

    public enum Mode: Equatable, Sendable {
        /// The normal settings window (no flag).
        case settings
        case releaseNotes(ReleaseNotesSelection)
        /// The flag with values that are not valid versions, or in the wrong order or count.
        case invalid
    }

    public static func arguments(for selection: ReleaseNotesSelection) -> [String] {
        switch selection {
        case .all:
            return [flag]
        case let .only(version):
            return [flag, version.description]
        case let .newer(than, upTo):
            return [flag, than.description, upTo.description]
        }
    }

    /// `arguments` without the program name.
    public static func mode(arguments: [String]) -> Mode {
        guard arguments.first == flag else { return .settings }
        var versions: [ReleaseVersion] = []
        for value in arguments.dropFirst() {
            guard !value.hasPrefix("v"), let version = ReleaseVersion(value) else { return .invalid }
            versions.append(version)
        }
        switch versions.count {
        case 0:
            return .releaseNotes(.all)
        case 1:
            return .releaseNotes(.only(versions[0]))
        case 2 where versions[0] < versions[1]:
            return .releaseNotes(.newer(than: versions[0], upTo: versions[1]))
        default:
            return .invalid
        }
    }
}
