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
/// so a switched-off setting means no network access at all: switching it off also cancels a request
/// that is still running and discards its result. There is no timer and no retry.
@MainActor
public final class UpdateCheckController {
    public private(set) var state: UpdateCheckState = .idle
    /// Fires after every state change.
    public var onStateChange: (@MainActor (UpdateCheckState) -> Void)?

    private let currentVersion: ReleaseVersion?
    private let transport: any ReleaseFeedTransport
    private let isEnabled: @MainActor () -> Bool
    /// The request that is running, so switching the setting off can cancel it.
    private var inFlight: Task<ReleaseFeedResponse, any Error>?
    /// Incremented for every request and whenever the setting is switched off. A request whose number is
    /// no longer current was superseded and must not touch the state.
    private var generation = 0
    private var hasCheckedAtLaunch = false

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

    /// The check at launch. Runs at most once per controller, whatever the caller does; later calls are
    /// no-ops. No-op unless `isEnabled()`.
    public func checkAtLaunch() async {
        guard !hasCheckedAtLaunch else { return }
        hasCheckedAtLaunch = true
        await run()
    }

    /// "Jetzt prüfen". No-op unless `isEnabled()`; no-op while a check is running.
    public func checkNow() async {
        await run()
    }

    /// Off: cancels a running request and goes back to `.idle`, so no update hint stays visible. On:
    /// nothing, there is no automatic check.
    public func settingDidChange(isEnabled: Bool) {
        guard !isEnabled else { return }
        generation += 1
        inFlight?.cancel()
        inFlight = nil
        setState(.idle)
    }

    private func run() async {
        // A caller that is already cancelled starts no request. (The settings pane's task is never cancelled in
        // production; the guard keeps the controller correct for any caller.)
        guard isEnabled(), !Task.isCancelled, state != .checking else { return }
        guard let currentVersion else {
            setState(.finished(.failed(.unknownCurrentVersion)))
            return
        }
        generation += 1
        let requestGeneration = generation
        setState(.checking)
        // A state callback may have switched the setting off meanwhile: then there is no request.
        guard requestGeneration == generation else { return }
        let transport = self.transport
        let request = Task { try await transport.fetchLatestRelease() }
        inFlight = request
        let result = await withTaskCancellationHandler {
            await request.result
        } onCancel: {
            request.cancel()
        }
        // Switched off meanwhile: `settingDidChange` already reset the state. Do not touch it.
        guard requestGeneration == generation else { return }
        inFlight = nil
        // The caller was cancelled meanwhile: no result, no failure message.
        if Task.isCancelled {
            setState(.idle)
            return
        }
        guard isEnabled() else {
            setState(.idle)
            return
        }
        switch result {
        case .success(let response):
            setState(.finished(UpdateCheck.outcome(for: response, currentVersion: currentVersion)))
        case .failure:
            setState(.finished(.failed(.network)))
        }
    }

    private func setState(_ new: UpdateCheckState) {
        guard new != state else { return }
        state = new
        onStateChange?(new)
    }
}
