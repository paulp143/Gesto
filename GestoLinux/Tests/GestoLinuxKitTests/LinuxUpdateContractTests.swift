import Testing
@testable import GestoLinuxKit

/// The Linux update layout and the file locations that older and newer releases both rely on (issue #273).
/// A self-update unpacks a newer archive next to an older install, and the older updater judges the archive
/// by these rules, so they are a public interface from 1.0 on (dev-docs/public-interface.md §5).
@Suite("Linux update contract (issue #273)")
struct LinuxUpdateContractTests {
    @Test("the files every update archive holds are stable")
    func requiredFilesAreStable() {
        #expect(LinuxUpdateLayout.requiredFiles == [
            "bin/gesto", "bin/gesto-agent", "bin/gesto-settings", "bin/gesto-update",
            "share/gesto/version", "share/gesto/update-key.gpg", "share/gesto/update-key.fingerprint",
            "share/gesto/setup-permissions.sh", "install-user.sh",
        ])
        #expect(LinuxUpdateLayout.executables == ["bin/gesto", "bin/gesto-agent", "bin/gesto-settings", "bin/gesto-update"])
    }

    @Test("the archive limits are stable")
    func limitsAreStable() {
        #expect(LinuxUpdateLayout.maximumEntries == 4096)
        #expect(LinuxUpdateLayout.maximumFileBytes == 268_435_456)
        #expect(LinuxUpdateLayout.maximumTotalBytes == 536_870_912)
    }

    @Test("the top folder is gesto-<version>")
    func topFolderName() {
        #expect(LinuxUpdateLayout.topFolderName(version: "1.0.0") == "gesto-1.0.0")
        #expect(LinuxUpdateLayout.topFolderName(version: "12.34.56") == "gesto-12.34.56")
    }

    @Test("file locations are stable")
    func pathsAreStable() {
        let environment = ["XDG_CONFIG_HOME": "/cfg", "XDG_RUNTIME_DIR": "/run/u"]
        let executable = "/opt/gesto/bin/gesto"
        #expect(LinuxPaths.configDirectory(environment: environment) == "/cfg/gesto")
        #expect(LinuxPaths.userProfilesDirectory(environment: environment) == "/cfg/gesto/profiles")
        #expect(LinuxPaths.autostartFile(environment: environment) == "/cfg/autostart/gesto.desktop")
        #expect(LinuxPaths.releaseNotesStateFile(environment: environment) == "/cfg/gesto/release-notes-seen")
        #expect(LinuxPaths.runtimeLockFile(environment: environment) == "/run/u/gesto.lock")
        #expect(LinuxPaths.updateSocket(environment: environment) == "/run/u/gesto-update.sock")
        #expect(LinuxPaths.versionFile(executablePath: executable) == "/opt/gesto/bin/../share/gesto/version")
        #expect(LinuxPaths.updateKeyFile(executablePath: executable) == "/opt/gesto/bin/../share/gesto/update-key.gpg")
        #expect(LinuxPaths.updateFingerprintFile(executablePath: executable) == "/opt/gesto/bin/../share/gesto/update-key.fingerprint")
    }

    @Test("the apt command names the .deb file")
    func aptHint() {
        #expect(LinuxUpdatePaneModel.aptCommand(version: "1.0.0") == "sudo apt install ./gesto_1.0.0_amd64.deb")
    }
}
