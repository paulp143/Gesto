import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxPaths and DesktopEntry")
struct LinuxPathsTests {
    @Test func configDirectoryPrefersXDGConfigHome() {
        #expect(LinuxPaths.configDirectory(environment: ["XDG_CONFIG_HOME": "/cfg/", "HOME": "/home/u"]) == "/cfg/gesto")
    }

    @Test func homeFallback() {
        let environment = ["HOME": "/home/u"]
        #expect(LinuxPaths.configDirectory(environment: environment) == "/home/u/.config/gesto")
        #expect(LinuxPaths.autostartFile(environment: environment) == "/home/u/.config/autostart/gesto.desktop")
        #expect(LinuxPaths.userProfilesDirectory(environment: environment) == "/home/u/.config/gesto/profiles")
    }

    @Test func relativeXDGConfigIgnored() {
        #expect(LinuxPaths.configDirectory(environment: ["XDG_CONFIG_HOME": "cfg", "HOME": "/home/u"]) == "/home/u/.config/gesto")
        #expect(LinuxPaths.configDirectory(environment: ["HOME": "relative"]) == nil)
        #expect(LinuxPaths.configDirectory(environment: [:]) == nil)
    }

    @Test func runtimeLockPrefersRuntimeDir() {
        #expect(LinuxPaths.runtimeLockFile(environment: ["XDG_RUNTIME_DIR": "/run/user/1000", "HOME": "/h"]) == "/run/user/1000/gesto.lock")
        #expect(LinuxPaths.runtimeLockFile(environment: ["HOME": "/h"]) == "/h/.config/gesto/gesto.lock")
    }

    @Test func dataDirectoryEnvWins() {
        #expect(LinuxPaths.dataDirectory(environment: ["GESTO_DATA_DIR": "/data"], executablePath: "/opt/g/bin/gesto") == "/data")
        #expect(LinuxPaths.dataDirectory(environment: [:], executablePath: "/opt/g/bin/gesto") == "/opt/g/bin/../share/gesto")
    }

    @Test func siblingSharesTheDirectory() {
        #expect(LinuxPaths.sibling("gesto-agent", ofExecutable: "/opt/g/bin/gesto") == "/opt/g/bin/gesto-agent")
    }

    @Test func autostartEntryHasQuotedExec() throws {
        let entry = try #require(DesktopEntry.autostart(executablePath: "/home/u/.local/opt/gesto/bin/gesto"))
        #expect(entry.contains("Exec=\"/home/u/.local/opt/gesto/bin/gesto\"\n"))
        #expect(entry.hasPrefix("[Desktop Entry]\n"))
        #expect(entry.contains("X-GNOME-Autostart-enabled=true"))
    }

    @Test func desktopEntryEscapesQuotesDollarBackslash() {
        #expect(DesktopEntry.execValue("/a\"b") == #""/a\\"b""#)
        #expect(DesktopEntry.execValue("/a$b") == #""/a\\$b""#)
        #expect(DesktopEntry.execValue(#"/a\b"#) == #""/a\\\\b""#)
        #expect(DesktopEntry.execValue("/a b") == "\"/a b\"")
    }

    @Test func percentDoubled() {
        #expect(DesktopEntry.execValue("/a%b") == "\"/a%%b\"")
    }

    @Test func pathWithNewlineRejected() {
        #expect(DesktopEntry.autostart(executablePath: "/a\nExec=evil") == nil)
        #expect(DesktopEntry.autostart(executablePath: "relative/gesto") == nil)
    }

    @Test func isGestoAutostartRoundTrip() throws {
        let path = "/home/u/bin/gesto"
        let entry = try #require(DesktopEntry.autostart(executablePath: path))
        #expect(DesktopEntry.isGestoAutostart(entry, executablePath: path))
        #expect(!DesktopEntry.isGestoAutostart(entry, executablePath: "/other/gesto"))
        #expect(!DesktopEntry.isGestoAutostart("[Desktop Entry]\nExec=/home/u/bin/gesto\n", executablePath: path))
    }

    @Test func settingsLauncherHasWMClass() throws {
        let entry = try #require(DesktopEntry.settingsLauncher(executablePath: "/x/gesto-settings"))
        #expect(entry.contains("StartupWMClass=gesto-settings"))
        #expect(entry.contains("Name=Gesto Einstellungen"))
    }

    @Test func daemonLauncherContent() {
        let expected = """
            [Desktop Entry]
            Type=Application
            Name=Gesto
            Comment=Mausgesten in jeder App
            Exec="/usr/bin/gesto"
            Icon=input-mouse
            Terminal=false
            StartupNotify=false
            Categories=Utility;
            Keywords=Mausgesten;Gesten;Maus;

            """
        #expect(DesktopEntry.daemonLauncher(executablePath: "/usr/bin/gesto") == expected)
    }

    @Test func daemonLauncherRejectsUnsafePaths() {
        #expect(DesktopEntry.daemonLauncher(executablePath: "relative/gesto") == nil)
        #expect(DesktopEntry.daemonLauncher(executablePath: "/a\nb/gesto") == nil)
    }

    @Test func daemonLauncherIsRecognisedAsAutostart() throws {
        let path = "/home/u/.local/opt/gesto/bin/gesto"
        let entry = try #require(DesktopEntry.daemonLauncher(executablePath: path))
        #expect(DesktopEntry.isGestoAutostart(entry, executablePath: path))
    }

    @Test func versionFileAndResolvedVersion() {
        #expect(LinuxPaths.versionFile(executablePath: "/usr/bin/gesto-settings") == "/usr/bin/../share/gesto/version")
        #expect(LinuxPaths.versionFile(executablePath: "gesto-settings") == nil)
        #expect(LinuxPaths.resolvedVersion(fileText: "1.2.3\n", fallback: "0.1.0") == "1.2.3")
        #expect(LinuxPaths.resolvedVersion(fileText: "  0.4.0  ", fallback: "0.1.0") == "0.4.0")
        #expect(LinuxPaths.resolvedVersion(fileText: "not-a-version", fallback: "0.1.0") == "0.1.0")
        #expect(LinuxPaths.resolvedVersion(fileText: nil, fallback: "0.1.0") == "0.1.0")
    }

    @Test func updateSocketNeedsXdgRuntimeDir() {
        #expect(LinuxPaths.updateSocket(environment: ["XDG_RUNTIME_DIR": "/run/user/1000/"]) == "/run/user/1000/gesto-update.sock")
        #expect(LinuxPaths.updateSocket(environment: ["XDG_RUNTIME_DIR": "run", "HOME": "/h"]) == nil)
        #expect(LinuxPaths.updateSocket(environment: ["HOME": "/h"]) == nil)
    }

    @Test func shellSocketNeedsXdgRuntimeDir() {
        #expect(LinuxPaths.shellSocket(environment: ["XDG_RUNTIME_DIR": "/run/user/1000/"]) == "/run/user/1000/gesto-shell.sock")
        #expect(LinuxPaths.shellSocket(environment: ["XDG_RUNTIME_DIR": "run", "HOME": "/h"]) == nil)
        #expect(LinuxPaths.shellSocket(environment: ["HOME": "/h"]) == nil)
    }

    @Test func updateKeyFileIgnoresGestoDataDir() {
        #expect(
            LinuxPaths.updateKeyFile(executablePath: "/x/bin/gesto-update") == "/x/bin/../share/gesto/update-key.gpg"
        )
        #expect(LinuxPaths.updateKeyFile(executablePath: "gesto-update") == nil)
        #expect(LinuxPaths.updateKeyFile(executablePath: "/x/bin/a\u{0A}b") == nil)
    }

    @Test func installPrefixNeedsABinFolder() {
        #expect(LinuxPaths.installPrefix(executablePath: "/x/bin/gesto-update") == "/x")
        #expect(LinuxPaths.installPrefix(executablePath: "/usr/bin/gesto-update") == "/usr")
        #expect(LinuxPaths.installPrefix(executablePath: "/bin/gesto-update") == "/")
        #expect(LinuxPaths.installPrefix(executablePath: "/x/sbin/gesto-update") == nil)
        #expect(LinuxPaths.installPrefix(executablePath: "/x/gesto-update") == nil)
        #expect(LinuxPaths.installPrefix(executablePath: "bin/gesto-update") == nil)
    }

    @Test func releaseVersionNeedsThreePlainNumbers() {
        #expect(LinuxPaths.releaseVersion(fileText: " 1.2.3\n")?.description == "1.2.3")
        #expect(LinuxPaths.releaseVersion(fileText: "v1.2.3") == nil)
        #expect(LinuxPaths.releaseVersion(fileText: "1.2") == nil)
        #expect(LinuxPaths.releaseVersion(fileText: nil) == nil)
    }


    @Test func updateFingerprintFileIgnoresGestoDataDir() {
        #expect(
            LinuxPaths.updateFingerprintFile(executablePath: "/x/bin/gesto-update") == "/x/bin/../share/gesto/update-key.fingerprint"
        )
        #expect(LinuxPaths.updateFingerprintFile(executablePath: "gesto-update") == nil)
    }
}

@Suite("Release notes paths (issue #243)")
struct LinuxReleaseNotesPathsTests {
    @Test func releaseNotesFileNextToTheVersionFile() {
        #expect(LinuxPaths.releaseNotesFile(executablePath: "/x/bin/gesto", language: .german) == "/x/bin/../share/gesto/ReleaseNotes.md")
        #expect(LinuxPaths.releaseNotesFile(executablePath: "/x/bin/gesto", language: .german) == LinuxPaths.versionFile(executablePath: "/x/bin/gesto").map { String($0.dropLast("version".count)) + "ReleaseNotes.md" })
    }

    @Test func englishReleaseNotesFileHasItsOwnName() {
        #expect(LinuxPaths.releaseNotesFile(executablePath: "/x/bin/gesto", language: .english) == "/x/bin/../share/gesto/ReleaseNotes.en.md")
    }

    @Test func unsafeOrRelativeExecutableGivesNoFile() {
        for language in Language.allCases {
            #expect(LinuxPaths.releaseNotesFile(executablePath: "bin/gesto", language: language) == nil)
            #expect(LinuxPaths.releaseNotesFile(executablePath: "/x/\u{202E}gesto", language: language) == nil)
        }
    }

    @Test func stateFileUnderConfigDirectory() {
        #expect(LinuxPaths.releaseNotesStateFile(environment: ["XDG_CONFIG_HOME": "/cfg", "HOME": "/h"]) == "/cfg/gesto/release-notes-seen")
        #expect(LinuxPaths.releaseNotesStateFile(environment: ["HOME": "/h"]) == "/h/.config/gesto/release-notes-seen")
        #expect(LinuxPaths.releaseNotesStateFile(environment: [:]) == nil)
    }
}
