import GestoAgentProtocol
import Testing
@testable import GestoLinuxKit

@Suite("LinuxUpdatePaneModel")
struct LinuxUpdatePaneModelTests {
    private func status(
        check: UpdateStatusMessage.Check = .idle,
        install: UpdateStatusMessage.Install = .idle,
        blocker: UpdateStatusMessage.Blocker = .none,
        isDebianPackage: Bool = false
    ) -> UpdateStatusMessage {
        UpdateStatusMessage(check: check, install: install, blocker: blocker, isDebianPackage: isDebianPackage)
    }

    private func presentation(_ status: UpdateStatusMessage, enabled: Bool = true) -> LinuxUpdatePanePresentation {
        LinuxUpdatePaneModel.presentation(settingEnabled: enabled, connection: .connected(status))
    }

    @Test func unavailableAgentText() {
        let shown = LinuxUpdatePaneModel.presentation(settingEnabled: true, connection: .unavailable)
        #expect(shown.statusText == "Update-Prüfung nicht erreichbar. Läuft Gesto?")
        #expect(!shown.isCheckNowEnabled)
        #expect(shown.installRow == .hidden)
        let off = LinuxUpdatePaneModel.presentation(settingEnabled: false, connection: .unavailable)
        #expect(off.statusText == nil)
    }

    @Test func checkNowNeedsBothSettingAndAgentAndNoBusyState() {
        #expect(presentation(status()).isCheckNowEnabled)
        #expect(!presentation(status(), enabled: false).isCheckNowEnabled)
        #expect(!LinuxUpdatePaneModel.presentation(settingEnabled: true, connection: .unavailable).isCheckNowEnabled)
        #expect(!presentation(status(check: .checking)).isCheckNowEnabled)
        #expect(!presentation(status(install: .verifying)).isCheckNowEnabled)
        #expect(presentation(status(install: .failed(.network))).isCheckNowEnabled)
    }

    @Test func offerOnlyWhenInstallableAndUnblocked() {
        let available = UpdateStatusMessage.Check.available(version: "0.2.0", installable: true)
        #expect(presentation(status(check: available)).installRow == .offer)
        #expect(presentation(status(check: available)).releasePageVersion == "0.2.0")
        #expect(presentation(status(check: .available(version: "0.2.0", installable: false))).installRow != .offer)
        #expect(presentation(status(check: available, blocker: .notReleaseSigned)).installRow != .offer)
        #expect(presentation(status(check: .upToDate(version: "0.2.0"))).installRow == .hidden)
        #expect(presentation(status(check: .upToDate(version: "0.2.0"))).releasePageVersion == nil)
    }

    @Test func debianBlockerShowsTheAptCommand() {
        let shown = presentation(status(
            check: .available(version: "0.2.0", installable: false), blocker: .systemManaged, isDebianPackage: true
        ))
        #expect(shown.installRow == .blocked(
            text: "Gesto ist als Paket installiert. Neue Version installieren mit:",
            command: "sudo apt install ./gesto_0.2.0_amd64.deb"
        ))
        #expect(shown.releasePageVersion == "0.2.0")
    }

    @Test func otherBlockersShowTextAndPage() {
        let available = UpdateStatusMessage.Check.available(version: "0.2.0", installable: false)
        let cases: [(UpdateStatusMessage.Blocker, String)] = [
            (.systemManaged, "Gesto liegt außerhalb deines Benutzerordners und kann sich nicht selbst aktualisieren."),
            (.notReleaseSigned, "Diese Gesto-Version ist nicht signiert und kann sich nicht selbst aktualisieren."),
            (.readOnlyVolume, "Gesto liegt auf einem schreibgeschützten Datenträger und kann sich nicht selbst aktualisieren."),
            (.folderNotWritable, "Der Ordner von Gesto ist nicht beschreibbar. Gesto kann sich nicht selbst aktualisieren."),
        ]
        for (blocker, text) in cases {
            let shown = presentation(status(check: available, blocker: blocker))
            #expect(shown.installRow == .blocked(text: text, command: nil))
            #expect(shown.releasePageVersion == "0.2.0")
        }
        #expect(LinuxUpdatePaneModel.blockerText(.none, isDebianPackage: false) == nil)
    }

    @Test func notInstallableWithoutBlockerShowsThePage() {
        let shown = presentation(status(check: .available(version: "0.2.0", installable: false)))
        #expect(shown.installRow == .blocked(text: "Gesto 0.2.0 ist verfügbar.", command: nil))
        #expect(shown.releasePageVersion == "0.2.0")
    }

    @Test func progressTextAndFraction() {
        let downloading = presentation(status(
            check: .available(version: "0.2.0", installable: true), install: .downloading(received: 29, total: 100)
        ))
        #expect(downloading.installRow == .progress(text: "Lädt das Update … 29 %", fraction: 0.29, canCancel: true))
        let unknown = presentation(status(install: .downloading(received: 5, total: 0)))
        #expect(unknown.installRow == .progress(text: "Lädt das Update … 0 %", fraction: nil, canCancel: true))
        #expect(presentation(status(install: .verifying)).installRow
            == .progress(text: "Prüft das Update …", fraction: nil, canCancel: true))
        #expect(presentation(status(install: .installing)).installRow
            == .progress(text: "Installiert das Update …", fraction: nil, canCancel: false))
    }

    @Test func confirmationVersionOnlyWhileAwaiting() {
        #expect(presentation(status(install: .awaitingConfirmation(version: "0.2.0"))).confirmationVersion == "0.2.0")
        #expect(presentation(status(install: .awaitingConfirmation(version: "0.2.0"))).installRow
            == .progress(text: "Update geprüft, wartet auf Bestätigung.", fraction: nil, canCancel: true))
        #expect(presentation(status(install: .installing)).confirmationVersion == nil)
        #expect(presentation(status()).confirmationVersion == nil)
        #expect(LinuxUpdatePaneModel.confirmTitle(version: "0.2.0") == "Gesto 0.2.0 installieren?")
    }

    @Test func settingOffShowsNothing() {
        let stale = status(check: .available(version: "0.2.0", installable: true), install: .failed(.network))
        let shown = presentation(stale, enabled: false)
        #expect(shown.statusText == nil)
        #expect(shown.installRow == .hidden)
        #expect(shown.failureText == nil)
        #expect(shown.releasePageVersion == nil)
    }

    @Test func failureTextsMatchMacOSWording() {
        let checks: [(UpdateStatusMessage.CheckFailure, String)] = [
            (.network, "Keine Verbindung zu GitHub. Später erneut versuchen."),
            (.rateLimited, "GitHub begrenzt gerade die Anfragen. Später erneut versuchen."),
            (.unexpectedResponse, "Die Antwort von GitHub war unerwartet."),
            (.unknownCurrentVersion, "Die eigene Version ist unbekannt."),
            (.helperUnavailable, "Die Update-Prüfung konnte nicht gestartet werden."),
        ]
        for (failure, text) in checks {
            #expect(presentation(status(check: .failed(failure))).statusText == text)
        }
        let installs: [(UpdateStatusMessage.InstallFailure, String)] = [
            (.network, "Das Update konnte nicht geladen werden. Später erneut versuchen."),
            (.unexpectedResponse, "GitHub hat das Update nicht wie erwartet geliefert."),
            (.tooLarge, "Das Update ist größer als angekündigt und wurde verworfen."),
            (.invalidArchive, "Das Update-Paket ist beschädigt und wurde verworfen."),
            (.signatureInvalid, "Die Signatur des Updates passt nicht zu Gesto. Es wurde nicht installiert."),
            (.versionMismatch, "Die Version im Update passt nicht. Es wurde nicht installiert."),
            (.installFailed, "Gesto konnte nicht ersetzt werden. Die bisherige Version bleibt."),
            (.storageFailed, "Das Update konnte nicht gespeichert werden. Ist genug Speicherplatz frei?"),
        ]
        for (failure, text) in installs {
            #expect(presentation(status(install: .failed(failure))).failureText == text)
        }
        #expect(presentation(status(check: .checking)).statusText == "Suche nach Updates …")
        #expect(presentation(status(check: .upToDate(version: "0.1.0"))).statusText == "Gesto ist aktuell (0.1.0).")
        #expect(presentation(status(check: .noPublishedRelease)).statusText == "Noch keine veröffentlichte Version gefunden.")
    }

    @Test func aptCommandNamesTheDebianPackage() {
        #expect(LinuxUpdatePaneModel.aptCommand(version: "1.2.3") == "sudo apt install ./gesto_1.2.3_amd64.deb")
    }
}
