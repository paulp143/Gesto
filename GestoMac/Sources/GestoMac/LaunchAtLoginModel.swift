import Observation
import os

/// "Bei Anmeldung starten" toggle. Reads the system state only on `refresh()` (window open,
/// app activation, after each change). No launch-time cost, no polling.
@MainActor
@Observable
final class LaunchAtLoginModel {
    static let failureMessage = "Der Anmeldestart konnte nicht geändert werden."
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "loginItem")

    private(set) var status: LoginItemStatus = .disabled
    /// Set when the last change did not reach the requested state; cleared by the next change.
    private(set) var errorMessage: String?
    @ObservationIgnored private let service: any LoginItemService

    init(service: any LoginItemService) {
        self.service = service
    }

    /// Binding target. `true` while registered (enabled or awaiting approval).
    var isEnabled: Bool {
        get { status != .disabled }
        set { setEnabled(newValue) }
    }

    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = service.status
    }

    func openSystemSettings() {
        service.openSystemSettings()
    }

    private func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        refresh()
        guard enabled != isEnabled else { return }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            Self.logger.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
        if isEnabled != enabled {
            errorMessage = Self.failureMessage
        }
    }
}
