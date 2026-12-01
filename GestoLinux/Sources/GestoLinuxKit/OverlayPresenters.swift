import GestoAgentProtocol
import GestoCore

/// Turns the stroke progress of the evdev reader into HUD messages for the agent (issue #172).
///
/// The HUD appears when the stroke leaves the click radius and shows the arrows so far and the action
/// they would trigger. Progress and stroke end reach the main actor in separate tasks, so the presenter
/// tracks whether a stroke is running and ignores progress outside one: a late `.directions` must not
/// bring the HUD back after the stroke ended.
@MainActor
public final class StrokeHudPresenter {
    /// Set once the agent reports it can draw the HUD (`ready(hud: true)`). Off: nothing is sent.
    public var isEnabled = false
    /// Set once the agent reports it can draw the trail line (`ready(trail: true)`, issue #177). Off: no
    /// stroke-begin or trail-point messages go out.
    public var isTrailEnabled = false
    /// The help bar to hide when a stroke starts.
    public weak var helpBar: HelpBarPresenter?

    private let send: @MainActor (DaemonToAgent) -> Void
    private let label: @MainActor (Gesture) -> String?
    private var isStrokeActive = false
    private var isVisible = false

    public init(send: @escaping @MainActor (DaemonToAgent) -> Void, label: @escaping @MainActor (Gesture) -> String?) {
        self.send = send
        self.label = label
    }

    public func handle(_ progress: StrokeProgress) {
        guard isEnabled else { return }
        switch progress {
        case .pressed:
            isStrokeActive = true
            helpBar?.hide()
            // The agent samples the pointer now: the start of the trail and of a HUD "at the pointer".
            send(.strokeBegin)
        case .visible:
            guard isStrokeActive else { return }
            showIfNeeded()
        case .directions(let gesture):
            guard isStrokeActive else { return }
            showIfNeeded()
            send(.hudUpdate(arrows: LinuxActionPresentation.arrows(gesture), label: label(gesture) ?? ""))
        }
    }

    /// A coalesced trail tick of the reader (issue #177). Late ticks (after the stroke ended) and ticks before
    /// the HUD is visible are dropped, like late progress.
    public func trailMoved() {
        guard isEnabled, isTrailEnabled, isStrokeActive, isVisible else { return }
        send(.trailPoint)
    }

    public func strokeEnded(_ end: StrokeEnd) {
        isStrokeActive = false
        guard isVisible else { return }
        isVisible = false
        send(.hudHide)
    }

    private func showIfNeeded() {
        guard !isVisible else { return }
        isVisible = true
        send(.hudShow)
    }
}

/// Decides when the help bar appears and what it lists (issue #172).
///
/// Shown on every app activation while gestures run and the user left it on (`HelpBarActivationPolicy`),
/// hidden when Gesto's own settings window becomes active or a stroke starts. The agent hides it after
/// the configured seconds by itself, so `isShown` can stay `true` a little longer than the bar does;
/// a redundant `helpBarHide` is harmless.
@MainActor
public final class HelpBarPresenter {
    /// Rows shown at most; the bar is a hint, not a list of everything.
    public static let rowLimit = 8

    /// Set once the agent can draw the help bar (X11). Off: nothing is sent.
    public var isEnabled = false
    public private(set) var isShown = false

    private let send: @MainActor (DaemonToAgent) -> Void

    public init(send: @escaping @MainActor (DaemonToAgent) -> Void) {
        self.send = send
    }

    public func appActivated(_ identifier: String?, status: GestureInputStatus, settings: GestoSettings, catalog: ProfileCatalog) {
        guard isEnabled else { return }
        let decision = HelpBarActivationPolicy.decision(
            forActivatedBundleIdentifier: identifier,
            ownBundleIdentifier: LinuxAppIdentity.settingsAppIdentifier,
            showsOnActivation: settings.showsHelpBarOnActivation,
            status: status
        )
        switch decision {
        case .show:
            let bindings = catalog.helpBarBindings(
                forBundleIdentifier: identifier,
                disabledActions: settings.disabledActions,
                limit: Self.rowLimit
            )
            let rows = bindings.map {
                HelpBarRow(arrows: LinuxActionPresentation.arrows($0.gesture), label: LinuxActionPresentation.title(for: $0.action))
            }
            let title = LinuxActionPresentation.helpBarTitle(
                appIdentifier: identifier,
                hasProfile: catalog.profile(forBundleIdentifier: identifier) != nil
            )
            isShown = true
            send(.helpBar(title: title, rows: rows, seconds: settings.helpBarDurationSeconds))
        case .hide:
            hide()
        case .ignore:
            break
        }
    }

    public func hide() {
        guard isEnabled, isShown else { return }
        isShown = false
        send(.helpBarHide)
    }
}
