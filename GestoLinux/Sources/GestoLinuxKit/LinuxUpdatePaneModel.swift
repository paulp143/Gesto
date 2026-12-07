import GestoAgentProtocol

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

/// The German texts and the decisions of the "Updates" section of `gesto-settings` (issue #208). The wording
/// of the check and install messages is the same as in the macOS app.
public enum LinuxUpdatePaneModel {
    public static let sectionTitle = "Updates"
    public static let toggleTitle = "Nach Updates suchen"
    public static let toggleHint = "Beim Start und auf Knopfdruck fragt Gesto per HTTPS bei GitHub nach der neuesten Version. GitHub sieht dabei deine IP-Adresse. Sonst wird nichts gesendet. Es wird nichts automatisch geladen."
    public static let checkNowTitle = "Jetzt prüfen"
    public static let installTitle = "Jetzt installieren"
    public static let cancelTitle = "Abbrechen"
    public static let openPageTitle = "Release-Seite öffnen"
    public static let confirmButton = "Installieren und neu starten"
    public static let confirmMessage = "Gesto wird beendet und neu gestartet."
    public static let unavailableText = "Update-Prüfung nicht erreichbar. Läuft Gesto?"

    public static func confirmTitle(version: String) -> String {
        "Gesto \(version) installieren?"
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
                ? "Gesto ist als Paket installiert. Neue Version von der Release-Seite laden und installieren mit:"
                : "Gesto liegt außerhalb deines Benutzerordners und kann sich nicht selbst aktualisieren."
        case .notReleaseSigned:
            return "Diese Gesto-Version ist nicht signiert und kann sich nicht selbst aktualisieren."
        case .readOnlyVolume:
            return "Gesto liegt auf einem schreibgeschützten Datenträger und kann sich nicht selbst aktualisieren."
        case .folderNotWritable:
            return "Der Ordner von Gesto ist nicht beschreibbar. Gesto kann sich nicht selbst aktualisieren."
        case .notDedicatedFolder:
            return "Der Ordner von Gesto heißt nicht „gesto“ oder enthält andere Dateien als bin/ und share/. "
                + "Gesto kann sich nicht selbst aktualisieren."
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
            return "Suche nach Updates …"
        case .available(let version, _):
            return "Gesto \(version) ist verfügbar."
        case .upToDate(let version):
            return "Gesto ist aktuell (\(version))."
        case .noPublishedRelease:
            return "Noch keine veröffentlichte Version gefunden."
        case .failed(let failure):
            switch failure {
            case .network: return "Keine Verbindung zu GitHub. Später erneut versuchen."
            case .rateLimited: return "GitHub begrenzt gerade die Anfragen. Später erneut versuchen."
            case .unexpectedResponse: return "Die Antwort von GitHub war unerwartet."
            case .unknownCurrentVersion: return "Die eigene Version ist unbekannt."
            case .helperUnavailable: return "Die Update-Prüfung konnte nicht gestartet werden."
            }
        }
    }

    private static func installText(_ install: UpdateStatusMessage.Install) -> String? {
        switch install {
        case .idle:
            return nil
        case .downloading(let received, let total):
            return "Lädt das Update … \(percent(received: received, total: total)) %"
        case .verifying:
            return "Prüft das Update …"
        case .awaitingConfirmation:
            return "Update geprüft, wartet auf Bestätigung."
        case .installing:
            return "Installiert das Update …"
        case .failed(let failure):
            switch failure {
            case .network: return "Das Update konnte nicht geladen werden. Später erneut versuchen."
            case .unexpectedResponse: return "GitHub hat das Update nicht wie erwartet geliefert."
            case .tooLarge: return "Das Update ist größer als angekündigt und wurde verworfen."
            case .invalidArchive: return "Das Update-Paket ist beschädigt und wurde verworfen."
            case .signatureInvalid: return "Die Signatur des Updates passt nicht zu Gesto. Es wurde nicht installiert."
            case .versionMismatch: return "Die Version im Update passt nicht. Es wurde nicht installiert."
            case .installFailed: return "Gesto konnte nicht ersetzt werden. Die bisherige Version bleibt."
            case .storageFailed: return "Das Update konnte nicht gespeichert werden. Ist genug Speicherplatz frei?"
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
