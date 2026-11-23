/// Where the opt-in update check currently stands (issue #133).
public enum UpdateCheckState: Equatable, Sendable {
    case idle
    case checking
    case finished(UpdateCheckOutcome)

    /// Non-nil only for `.finished(.updateAvailable)`.
    public var availableUpdate: ReleaseInfo? {
        if case .finished(.updateAvailable(let info)) = self { return info }
        return nil
    }
}

/// Runs the opt-in update check (issue #133). With `isEnabled()` false the transport is never called,
/// so a switched-off setting means no network access at all. There is no timer and no retry.
@MainActor
public final class UpdateCheckController {
    public private(set) var state: UpdateCheckState = .idle
    /// Fires after every state change.
    public var onStateChange: (@MainActor (UpdateCheckState) -> Void)?

    private let currentVersion: ReleaseVersion?
    private let transport: any ReleaseFeedTransport
    private let isEnabled: @MainActor () -> Bool

    /// `currentVersion` is nil if the running app's version is unknown; then no request is made.
    public init(
        currentVersion: ReleaseVersion?,
        transport: any ReleaseFeedTransport,
        isEnabled: @escaping @MainActor () -> Bool
    ) {
        self.currentVersion = currentVersion
        self.transport = transport
        self.isEnabled = isEnabled
    }

    /// Called once per launch. No-op unless `isEnabled()`.
    public func checkAtLaunch() async {
        await run()
    }

    /// "Jetzt prüfen". No-op unless `isEnabled()`; no-op while a check is running.
    public func checkNow() async {
        await run()
    }

    /// Off: back to `.idle`, so no update hint stays visible. On: nothing, there is no automatic check.
    public func settingDidChange(isEnabled: Bool) {
        if !isEnabled {
            setState(.idle)
        }
    }

    private func run() async {
        guard isEnabled(), state != .checking else { return }
        guard let currentVersion else {
            setState(.finished(.failed(.unknownCurrentVersion)))
            return
        }
        setState(.checking)
        let response: ReleaseFeedResponse
        do {
            response = try await transport.fetchLatestRelease()
        } catch {
            setState(isEnabled() ? .finished(.failed(.network)) : .idle)
            return
        }
        guard isEnabled() else {
            setState(.idle)
            return
        }
        setState(.finished(UpdateCheck.outcome(for: response, currentVersion: currentVersion)))
    }

    private func setState(_ new: UpdateCheckState) {
        state = new
        onStateChange?(new)
    }
}
