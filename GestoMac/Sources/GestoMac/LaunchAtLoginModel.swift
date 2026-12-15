import Foundation
import GestoCore
import Observation
import os

/// "Bei Anmeldung starten" toggle. Reads the system state only on `refresh()` (window open,
/// app activation, after each change). No query on a normal launch (only the first-launch
/// onboarding opens the window), no polling.
@MainActor
@Observable
final class LaunchAtLoginModel {
    static var failureMessage: String {
        Localization.text(de: "Der Anmeldestart konnte nicht geändert werden.", en: "Launching at login could not be changed.")
    }
    private static let logger = Logger(subsystem: "com.gesto.app", category: "loginItem")

    private(set) var status: LoginItemStatus = .disabled
    /// Set when the last change did not reach the requested state; cleared by the next change or
    /// when `refresh()` sees a different system state.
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

    /// Re-reads the system state. A changed state clears the error message: it described a
    /// failed change that the system state has since overtaken (e.g. fixed in System Settings).
    func refresh() {
        let current = service.status
        if current != status {
            errorMessage = nil
        }
        status = current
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
            // Only domain and code: the localized text can contain the app's file path.
            let nsError = error as NSError
            Self.logger.error("Login item change failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
        }
        refresh()
        if isEnabled != enabled {
            errorMessage = Self.failureMessage
        }
    }
}
