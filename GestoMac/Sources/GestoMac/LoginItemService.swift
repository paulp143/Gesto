import ServiceManagement

/// Launch-at-login state as Gesto shows it.
enum LoginItemStatus: Sendable, Equatable {
    case disabled
    case enabled
    /// Registered, but the user must allow it in System Settings → Login Items.
    case requiresApproval
}

/// Platform seam for launch at login, so the toggle logic is testable without SMAppService.
@MainActor
protocol LoginItemService: AnyObject {
    /// Current system state. Reads system state; call on events only.
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    /// Opens System Settings → General → Login Items.
    func openSystemSettings()
}

/// `SMAppService.mainApp` implementation. The system is the source of truth; nothing is cached.
@MainActor
final class SMAppServiceLoginItem: LoginItemService {
    var status: LoginItemStatus { Self.status(for: SMAppService.mainApp.status) }

    func register() throws {
        try SMAppService.mainApp.register()
    }

    func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// `.notFound` counts as not registered: some macOS versions report it for an app that has
    /// never registered, and the toggle must stay usable.
    nonisolated static func status(for status: SMAppService.Status) -> LoginItemStatus {
        switch status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered, .notFound: .disabled
        @unknown default: .disabled
        }
    }
}
