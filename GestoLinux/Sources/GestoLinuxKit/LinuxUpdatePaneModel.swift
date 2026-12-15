import GestoAgentProtocol
import GestoCore

/// What the settings window knows about the update hub of the agent (issue #208).
public enum LinuxUpdateConnection: Equatable, Sendable {
    /// Connected; the latest status the hub sent.
    case connected(UpdateStatusMessage)
    /// No hub reachable (no agent, no runtime directory, or it just restarted).
    case unavailable
}

/// Everything the "Updates" section shows, decided in one place so that a test can read it: GTK's rendered
/// widgets cannot be read in a unit test (issue #208).
public struct LinuxUpdatePanePresentation: Equatable, Sendable {
    public enum InstallRow: Equatable, Sendable {
        case hidden
        /// "Jetzt installieren" next to the release page.
        case offer
        /// An install is running: its status line, the value of the progress bar (`nil`: indeterminate) and
        /// whether "Abbrechen" does anything.
        case progress(text: String, fraction: Double?, canCancel: Bool)
        /// This install cannot update itself (or the release has nothing for it): the reason and, for the
        /// .deb, the `apt` command to copy.
        case blocked(text: String, command: String?)
    }

    /// One short line about the check; `nil` while nothing was checked.
    public let statusText: String?
    public let isCheckNowEnabled: Bool
    public let installRow: InstallRow
    /// The error of the last install attempt; `nil` unless it failed.
    public let failureText: String?
    /// The version whose release page the "Release-Seite öffnen" button opens; `nil` hides the button.
    public let releasePageVersion: String?
    /// The version that waits for the restart confirmation; `nil` while none does.
    public let confirmationVersion: String?

    public init(
        statusText: String?,
        isCheckNowEnabled: Bool,
        installRow: InstallRow,
        failureText: String?,
        releasePageVersion: String?,
        confirmationVersion: String?
    ) {
        self.statusText = statusText
        self.isCheckNowEnabled = isCheckNowEnabled
        self.installRow = installRow
        self.failureText = failureText
        self.releasePageVersion = releasePageVersion
        self.confirmationVersion = confirmationVersion
    }
}

/// The texts (German and English) and the decisions of the "Updates" section of `gesto-settings` (issue #208). The wording
/// of the check and install messages is the same as in the macOS app.
public enum LinuxUpdatePaneModel {
    public static let sectionTitle = "Updates"
    public static var toggleTitle: String { Localization.text(de: "Nach Updates suchen", en: "Check for Updates") }
    public static var toggleHint: String {
        Localization.text(
            de: "Beim Start und auf Knopfdruck fragt Gesto per HTTPS bei GitHub nach der neuesten Version. GitHub sieht dabei deine IP-Adresse. Sonst wird nichts gesendet. Es wird nichts automatisch geladen.",
            en: "On launch and when you press the button, Gesto asks GitHub over HTTPS for the latest version. GitHub sees your IP address. Nothing else is sent. Nothing is downloaded automatically."
        )
    }
    public static var checkNowTitle: String { Localization.text(de: "Jetzt prüfen", en: "Check Now") }
    public static var installTitle: String { Localization.text(de: "Jetzt installieren", en: "Install Now") }
    public static var cancelTitle: String { Localization.text(de: "Abbrechen", en: "Cancel") }
    public static var openPageTitle: String { Localization.text(de: "Release-Seite öffnen", en: "Open Release Page") }
    public static var confirmButton: String {
        Localization.text(
            de: "Installieren und neu starten",
            en: "Install and Restart"
        )
    }
    public static var confirmMessage: String {
        Localization.text(
            de: "Gesto wird beendet und neu gestartet.",
            en: "Gesto will quit and restart."
        )
    }
    public static var unavailableText: String {
        Localization.text(
            de: "Update-Prüfung nicht erreichbar. Läuft Gesto?",
            en: "Update check not reachable. Is Gesto running?"
        )
    }

    public static func confirmTitle(version: String) -> String {
        Localization.text(de: "Gesto \(version) installieren?", en: "Install Gesto \(version)?")
    }

    /// The command that installs the downloaded package of `version`.
    public static func aptCommand(version: String) -> String {
        "sudo apt install ./gesto_\(version)_amd64.deb"
    }

    /// Why this install cannot update itself; `nil` if it can.
    public static func blockerText(_ blocker: UpdateStatusMessage.Blocker, isDebianPackage: Bool) -> String? {
        switch blocker {
        case .none:
            return nil
        case .systemManaged:
            return isDebianPackage
                ? Localization.text(de: "Gesto ist als Paket installiert. Neue Version von der Release-Seite laden und installieren mit:", en: "Gesto is installed as a package. Download the new version from the release page and install it with:")
                : Localization.text(de: "Gesto liegt außerhalb deines Benutzerordners und kann sich nicht selbst aktualisieren.", en: "Gesto is outside your home folder and cannot update itself.")
        case .notReleaseSigned:
            return Localization.text(de: "Diese Gesto-Version ist nicht signiert und kann sich nicht selbst aktualisieren.", en: "This version of Gesto is not signed and cannot update itself.")
        case .readOnlyVolume:
            return Localization.text(de: "Gesto liegt auf einem schreibgeschützten Datenträger und kann sich nicht selbst aktualisieren.", en: "Gesto is on a read-only volume and cannot update itself.")
        case .folderNotWritable:
            return Localization.text(de: "Der Ordner von Gesto ist nicht beschreibbar. Gesto kann sich nicht selbst aktualisieren.", en: "The Gesto folder is not writable. Gesto cannot update itself.")
        case .notDedicatedFolder:
            return Localization.text(
                de: "Der Ordner von Gesto heißt nicht „gesto“ oder enthält andere Dateien als bin/ und share/. Gesto kann sich nicht selbst aktualisieren.",
                en: "The Gesto folder is not named “gesto” or contains files other than bin/ and share/. Gesto cannot update itself."
            )
        }
    }

    public static func presentation(settingEnabled: Bool, connection: LinuxUpdateConnection) -> LinuxUpdatePanePresentation {
        guard settingEnabled else {
            return LinuxUpdatePanePresentation(
                statusText: nil, isCheckNowEnabled: false, installRow: .hidden, failureText: nil,
                releasePageVersion: nil, confirmationVersion: nil
            )
        }
        guard case .connected(let status) = connection else {
            return LinuxUpdatePanePresentation(
                statusText: unavailableText, isCheckNowEnabled: false, installRow: .hidden, failureText: nil,
                releasePageVersion: nil, confirmationVersion: nil
            )
        }
        let installIsBusy = isBusy(status.install)
        var releasePageVersion: String?
        if case .available(let version, _) = status.check { releasePageVersion = version }
        var confirmationVersion: String?
        if case .awaitingConfirmation(let version) = status.install { confirmationVersion = version }
        return LinuxUpdatePanePresentation(
            statusText: checkText(status.check),
            isCheckNowEnabled: !installIsBusy && status.check != .checking,
            installRow: installRow(status, installIsBusy: installIsBusy),
            failureText: failureText(status.install),
            releasePageVersion: releasePageVersion,
            confirmationVersion: confirmationVersion
        )
    }

    // MARK: Parts

    private static func installRow(_ status: UpdateStatusMessage, installIsBusy: Bool) -> LinuxUpdatePanePresentation.InstallRow {
        if installIsBusy {
            return .progress(
                text: installText(status.install) ?? "",
                fraction: progressFraction(status.install),
                // The swap cannot be interrupted halfway.
                canCancel: status.install != .installing
            )
        }
        guard case .available(let version, let installable) = status.check else { return .hidden }
        // Until the self-install (11b) exists, only the .deb gets a row: its `apt` command. Other installs get the
        // release page button and no row, so the status line is not repeated and no reason is shown that a
        // self-install would have to explain.
        if status.isDebianPackage, let text = blockerText(status.blocker, isDebianPackage: true) {
            return .blocked(text: text, command: aptCommand(version: version))
        }
        return installable && status.blocker == .none ? .offer : .hidden
    }

    private static func isBusy(_ install: UpdateStatusMessage.Install) -> Bool {
        switch install {
        case .downloading, .verifying, .awaitingConfirmation, .installing: true
        case .idle, .failed: false
        }
    }

    private static func checkText(_ check: UpdateStatusMessage.Check) -> String? {
        switch check {
        case .idle:
            return nil
        case .checking:
            return Localization.text(de: "Suche nach Updates …", en: "Checking for updates …")
        case .available(let version, _):
            return Localization.text(de: "Gesto \(version) ist verfügbar.", en: "Gesto \(version) is available.")
        case .upToDate(let version):
            return Localization.text(de: "Gesto ist aktuell (\(version)).", en: "Gesto is up to date (\(version)).")
        case .noPublishedRelease:
            return Localization.text(de: "Noch keine veröffentlichte Version gefunden.", en: "No published version found yet.")
        case .failed(let failure):
            switch failure {
            case .network: return Localization.text(de: "Keine Verbindung zu GitHub. Später erneut versuchen.", en: "No connection to GitHub. Try again later.")
            case .rateLimited: return Localization.text(de: "GitHub begrenzt gerade die Anfragen. Später erneut versuchen.", en: "GitHub is currently limiting requests. Try again later.")
            case .unexpectedResponse: return Localization.text(de: "Die Antwort von GitHub war unerwartet.", en: "The response from GitHub was unexpected.")
            case .unknownCurrentVersion: return Localization.text(de: "Die eigene Version ist unbekannt.", en: "The version of this app is unknown.")
            case .helperUnavailable: return Localization.text(de: "Die Update-Prüfung konnte nicht gestartet werden.", en: "The update check could not be started.")
            }
        }
    }

    private static func installText(_ install: UpdateStatusMessage.Install) -> String? {
        switch install {
        case .idle:
            return nil
        case .downloading(let received, let total):
            return Localization.text(de: "Lädt das Update … \(percent(received: received, total: total)) %", en: "Downloading the update … \(percent(received: received, total: total)) %")
        case .verifying:
            return Localization.text(de: "Prüft das Update …", en: "Verifying the update …")
        case .awaitingConfirmation:
            return Localization.text(de: "Update geprüft, wartet auf Bestätigung.", en: "Update verified, waiting for confirmation.")
        case .installing:
            return Localization.text(de: "Installiert das Update …", en: "Installing the update …")
        case .failed(let failure):
            switch failure {
            case .network: return Localization.text(de: "Das Update konnte nicht geladen werden. Später erneut versuchen.", en: "The update could not be downloaded. Try again later.")
            case .unexpectedResponse: return Localization.text(de: "GitHub hat das Update nicht wie erwartet geliefert.", en: "GitHub did not deliver the update as expected.")
            case .tooLarge: return Localization.text(de: "Das Update ist größer als angekündigt und wurde verworfen.", en: "The update is larger than announced and was discarded.")
            case .invalidArchive: return Localization.text(de: "Das Update-Paket ist beschädigt und wurde verworfen.", en: "The update package is damaged and was discarded.")
            case .signatureInvalid: return Localization.text(de: "Die Signatur des Updates passt nicht zu Gesto. Es wurde nicht installiert.", en: "The signature of the update does not match Gesto. It was not installed.")
            case .versionMismatch: return Localization.text(de: "Die Version im Update passt nicht. Es wurde nicht installiert.", en: "The version in the update does not match. It was not installed.")
            case .installFailed: return Localization.text(de: "Gesto konnte nicht ersetzt werden. Die bisherige Version bleibt.", en: "Gesto could not be replaced. The current version stays.")
            case .storageFailed: return Localization.text(de: "Das Update konnte nicht gespeichert werden. Ist genug Speicherplatz frei?", en: "The update could not be saved. Is there enough free space?")
            }
        }
    }

    private static func failureText(_ install: UpdateStatusMessage.Install) -> String? {
        if case .failed = install { return installText(install) }
        return nil
    }

    private static func progressFraction(_ install: UpdateStatusMessage.Install) -> Double? {
        guard case .downloading(let received, let total) = install, total > 0 else { return nil }
        return min(max(Double(received) / Double(total), 0), 1)
    }

    /// Whole percent, from integers so that 29 % does not turn into 28 % by rounding error.
    private static func percent(received: Int, total: Int) -> Int {
        guard total > 0 else { return 0 }
        return min(max(received * 100 / total, 0), 100)
    }
}
