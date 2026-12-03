import GestoAgentProtocol
import GestoCore

/// Sends the "check for updates" setting to the agent, only when it changed (issue #207). The daemon passes
/// the flag on and does nothing else: it has no network code (`NetworkFreeDaemonTests`).
@MainActor
public final class UpdateSettingPresenter {
    private let send: @MainActor (DaemonToAgent) -> Void
    /// The value of the latest settings, sent or not; the agent gets it when it becomes ready.
    private var latest = false
    /// What the agent knows, to skip a message that changes nothing.
    private var sent: Bool?

    public init(send: @escaping @MainActor (DaemonToAgent) -> Void) {
        self.send = send
    }

    public func apply(_ settings: GestoSettings) {
        latest = settings.checksForUpdates
        guard latest != sent else { return }
        sent = latest
        send(.updateSetting(enabled: latest))
    }

    /// The agent (re)started and reported ready: it knows nothing yet, so the current value is sent again.
    public func agentReady() {
        sent = latest
        send(.updateSetting(enabled: latest))
    }
}
