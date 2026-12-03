/// The line protocol of the update messages (issue #207), in the same style as `AgentWireFormat`: one message
/// per line, fields separated by a tab. Every field is a fixed word, a number or a version, so nothing needs
/// escaping. A damaged line is dropped, never guessed. Pure and without imports.
public enum UpdateWireFormat {
    // MARK: Encoding

    /// One line with a trailing newline.
    public static func encode(_ command: UpdateCommand) -> String {
        switch command {
        case .setEnabled(let enabled): AgentWireFormat.line(["update-cmd", "set-enabled", enabled ? "1" : "0"])
        case .checkAtLaunch: AgentWireFormat.line(["update-cmd", "check-at-launch"])
        case .checkNow: AgentWireFormat.line(["update-cmd", "check-now"])
        case .install: AgentWireFormat.line(["update-cmd", "install"])
        case .confirm: AgentWireFormat.line(["update-cmd", "confirm"])
        case .cancel: AgentWireFormat.line(["update-cmd", "cancel"])
        }
    }

    /// One line with a trailing newline. A status is always nine fields: the kind, the check (kind and two
    /// arguments), the install (kind and two arguments), the blocker and the Debian flag.
    public static func encode(_ event: UpdateEvent) -> String {
        switch event {
        case .restartRequested:
            return AgentWireFormat.line(["update-restart"])
        case .status(let status):
            let check = checkFields(status.check)
            let install = installFields(status.install)
            return AgentWireFormat.line(
                ["update-status"] + check + install + [status.blocker.rawValue, status.isDebianPackage ? "1" : "0"]
            )
        }
    }

    // MARK: Decoding

    /// `line` without its newline; `nil` for an unknown kind, a wrong number of fields or a bad value.
    public static func decodeCommand(_ line: Substring) -> UpdateCommand? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard fields.count >= 2, fields[0] == "update-cmd" else { return nil }
        switch (fields[1], fields.count - 2) {
        case ("set-enabled", 1):
            guard let enabled = AgentWireFormat.flag(fields[2]) else { return nil }
            return .setEnabled(enabled)
        case ("check-at-launch", 0): return .checkAtLaunch
        case ("check-now", 0): return .checkNow
        case ("install", 0): return .install
        case ("confirm", 0): return .confirm
        case ("cancel", 0): return .cancel
        default: return nil
        }
    }

    /// `line` without its newline; same rules as `decodeCommand`.
    public static func decodeEvent(_ line: Substring) -> UpdateEvent? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard let kind = fields.first else { return nil }
        switch (kind, fields.count - 1) {
        case ("update-restart", 0):
            return .restartRequested
        case ("update-status", 8):
            guard let check = check(fields[1], fields[2], fields[3]),
                  let install = install(fields[4], fields[5], fields[6]),
                  let blocker = UpdateStatusMessage.Blocker(rawValue: String(fields[7])),
                  let isDebianPackage = AgentWireFormat.flag(fields[8]) else { return nil }
            return .status(UpdateStatusMessage(check: check, install: install, blocker: blocker, isDebianPackage: isDebianPackage))
        default:
            return nil
        }
    }

    // MARK: Helpers

    private static func checkFields(_ check: UpdateStatusMessage.Check) -> [String] {
        switch check {
        case .idle: ["idle", "", ""]
        case .checking: ["checking", "", ""]
        case .available(let version, let installable): ["available", version, installable ? "1" : "0"]
        case .upToDate(let version): ["up-to-date", version, ""]
        case .noPublishedRelease: ["none", "", ""]
        case .failed(let failure): ["failed", failure.rawValue, ""]
        }
    }

    private static func installFields(_ install: UpdateStatusMessage.Install) -> [String] {
        switch install {
        case .idle: ["idle", "", ""]
        case .downloading(let received, let total): ["downloading", String(received), String(total)]
        case .verifying: ["verifying", "", ""]
        case .awaitingConfirmation(let version): ["awaiting", version, ""]
        case .installing: ["installing", "", ""]
        case .failed(let failure): ["failed", failure.rawValue, ""]
        }
    }

    private static func check(_ kind: Substring, _ first: Substring, _ second: Substring) -> UpdateStatusMessage.Check? {
        switch kind {
        case "idle" where first.isEmpty && second.isEmpty: return .idle
        case "checking" where first.isEmpty && second.isEmpty: return .checking
        case "available":
            guard isVersion(first), let installable = AgentWireFormat.flag(second) else { return nil }
            return .available(version: String(first), installable: installable)
        case "up-to-date" where second.isEmpty:
            return isVersion(first) ? .upToDate(version: String(first)) : nil
        case "none" where first.isEmpty && second.isEmpty: return .noPublishedRelease
        case "failed" where second.isEmpty:
            return UpdateStatusMessage.CheckFailure(rawValue: String(first)).map { .failed($0) }
        default: return nil
        }
    }

    private static func install(_ kind: Substring, _ first: Substring, _ second: Substring) -> UpdateStatusMessage.Install? {
        switch kind {
        case "idle" where first.isEmpty && second.isEmpty: return .idle
        case "downloading":
            guard let received = AgentWireFormat.number(first), let total = AgentWireFormat.number(second) else { return nil }
            return .downloading(received: received, total: total)
        case "verifying" where first.isEmpty && second.isEmpty: return .verifying
        case "awaiting" where second.isEmpty:
            return isVersion(first) ? .awaitingConfirmation(version: String(first)) : nil
        case "installing" where first.isEmpty && second.isEmpty: return .installing
        case "failed" where second.isEmpty:
            return UpdateStatusMessage.InstallFailure(rawValue: String(first)).map { .failed($0) }
        default: return nil
        }
    }

    /// Three decimal numbers separated by dots, nothing else: no prefix, no sign, no spaces.
    private static func isVersion(_ field: Substring) -> Bool {
        let parts = field.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && parts.allSatisfy { AgentWireFormat.number($0) != nil }
    }
}
