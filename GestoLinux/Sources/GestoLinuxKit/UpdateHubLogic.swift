import GestoAgentProtocol

/// What the update hub of the agent has to do after an event (issue #207). The hub itself only carries
/// these out: starting and stopping the helper, writing to sockets, quitting Gesto.
public enum UpdateHubAction: Equatable, Sendable {
    /// Start the helper and send it these commands first.
    case spawnHelper(initial: [UpdateCommand])
    case sendToHelper(UpdateCommand)
    /// End the helper (setting switched off); its pending work is cancelled.
    case stopHelper
    /// Send the status to every connected settings window.
    case broadcast(UpdateStatusMessage)
    /// The tray entry that points at an update; `nil` removes it.
    case setTrayLabel(String?)
    /// The new version is in place: end Gesto so that the relaunch script can start it again.
    case quitGesto
}

/// The agent's update hub as a state machine without any I/O, so every rule is a plain test (issue #207).
/// The helper is started on demand and only while the setting is on; with the setting off, nothing runs.
public struct UpdateHubLogic: Sendable {
    /// The last status of the helper, or the idle status while nothing runs.
    public private(set) var status: UpdateStatusMessage
    public private(set) var isEnabled: Bool
    public private(set) var isHelperRunning: Bool
    /// The check at start runs once per agent run, not again when the setting is switched back on.
    private var hasCheckedAtLaunch = false

    public init() {
        status = .initial
        isEnabled = false
        isHelperRunning = false
    }

    /// The "check for updates" setting changed (or became known). The same value again does nothing.
    public mutating func settingChanged(isEnabled enabled: Bool) -> [UpdateHubAction] {
        guard enabled != isEnabled else { return [] }
        isEnabled = enabled
        if enabled {
            guard !hasCheckedAtLaunch else { return [] }
            hasCheckedAtLaunch = true
            isHelperRunning = true
            return [.spawnHelper(initial: [.setEnabled(true), .checkAtLaunch])]
        }
        var actions: [UpdateHubAction] = []
        if isHelperRunning {
            isHelperRunning = false
            actions.append(.stopHelper)
        }
        // What was found is stale once the check is off; what is known about this install stays.
        status = UpdateStatusMessage(
            check: .idle, install: .idle, blocker: status.blocker, isDebianPackage: status.isDebianPackage
        )
        actions.append(.broadcast(status))
        actions.append(.setTrayLabel(nil))
        return actions
    }

    /// A command of a settings window. Only the four user actions pass: the setting and the start check are
    /// the daemon's business, so a client cannot switch the network on. Ignored while the setting is off.
    public mutating func clientSent(_ command: UpdateCommand) -> [UpdateHubAction] {
        switch command {
        case .setEnabled, .checkAtLaunch:
            return []
        case .checkNow, .install, .confirm, .cancel:
            break
        }
        guard isEnabled else { return [] }
        if isHelperRunning { return [.sendToHelper(command)] }
        if command == .cancel {
            // Nothing runs that could be cancelled; a shown failure is only dismissed.
            return dismissFailures()
        }
        isHelperRunning = true
        return [.spawnHelper(initial: [.setEnabled(true), command])]
    }

    public mutating func helperSent(_ event: UpdateEvent) -> [UpdateHubAction] {
        switch event {
        case .status(let newStatus):
            status = newStatus
            return [.broadcast(newStatus), .setTrayLabel(UpdateStatusMapping.trayLabel(for: newStatus))]
        case .restartRequested:
            return [.quitGesto]
        }
    }

    /// The helper ended. Without a single status it never got going: the check failed. A download that was
    /// running is gone with the helper, and so is a check that was still waiting.
    public mutating func helperExited(status exitStatus: Int32, sentAnyStatus: Bool) -> [UpdateHubAction] {
        isHelperRunning = false
        // Ended on purpose (setting off): the state was already reset.
        guard isEnabled else { return [] }
        var check = status.check
        var install = status.install
        if !sentAnyStatus {
            check = .failed(.helperUnavailable)
        } else if check == .checking {
            check = .idle
        }
        switch install {
        case .downloading, .verifying, .awaitingConfirmation, .installing:
            install = .idle
        case .idle, .failed:
            break
        }
        guard check != status.check || install != status.install else { return [] }
        status = UpdateStatusMessage(
            check: check, install: install, blocker: status.blocker, isDebianPackage: status.isDebianPackage
        )
        return [.broadcast(status), .setTrayLabel(UpdateStatusMapping.trayLabel(for: status))]
    }

    /// A command could not be written, because its helper had ended: the helper is not running any more, and the
    /// command runs in a new one (a check or install) or dismisses a shown failure (a cancel).
    public mutating func helperRejected(_ command: UpdateCommand) -> [UpdateHubAction] {
        isHelperRunning = false
        guard isEnabled else { return [] }
        if command == .cancel { return dismissFailures() }
        isHelperRunning = true
        return [.spawnHelper(initial: [.setEnabled(true), command])]
    }

    public mutating func helperSpawnFailed() -> [UpdateHubAction] {
        helperExited(status: 127, sentAnyStatus: false)
    }

    private mutating func dismissFailures() -> [UpdateHubAction] {
        var check = status.check
        var install = status.install
        if case .failed = check { check = .idle }
        if case .failed = install { install = .idle }
        guard check != status.check || install != status.install else { return [] }
        status = UpdateStatusMessage(
            check: check, install: install, blocker: status.blocker, isDebianPackage: status.isDebianPackage
        )
        return [.broadcast(status)]
    }
}
