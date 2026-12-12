import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("gesto-settings release notes arguments (issue #243)")
struct LinuxReleaseNotesLaunchTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    @Test("Every selection survives the way to the arguments and back")
    func roundTrip() {
        let selections: [ReleaseNotesSelection] = [
            .all,
            .only(version("0.1.2")),
            .newer(than: version("0.0.5"), upTo: version("0.1.2")),
        ]
        for selection in selections {
            let arguments = LinuxReleaseNotesLaunch.arguments(for: selection)
            #expect(LinuxReleaseNotesLaunch.mode(arguments: arguments) == .releaseNotes(selection))
        }
    }

    @Test("Without the flag, the settings window opens")
    func settingsWithoutFlag() {
        #expect(LinuxReleaseNotesLaunch.mode(arguments: []) == .settings)
        #expect(LinuxReleaseNotesLaunch.mode(arguments: ["--foo"]) == .settings)
    }

    @Test("Bad values are invalid")
    func invalidValues() {
        #expect(LinuxReleaseNotesLaunch.mode(arguments: ["--release-notes", "v1.0.0"]) == .invalid)
        #expect(LinuxReleaseNotesLaunch.mode(arguments: ["--release-notes", "1.0"]) == .invalid)
        #expect(LinuxReleaseNotesLaunch.mode(arguments: ["--release-notes", "0.1.0", "0.1.2", "0.1.3"]) == .invalid)
        #expect(LinuxReleaseNotesLaunch.mode(arguments: ["--release-notes", "0.2.0", "0.1.0"]) == .invalid)
    }
}
