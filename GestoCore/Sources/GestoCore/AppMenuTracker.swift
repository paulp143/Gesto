/// Platform-independent state machine of the app menu. O(1) per event, no allocation.
///
/// The platform layer opens the menu with `open(at:)` after the opening gesture ended. While it
/// is open, a primary-button click on an icon selects that app; every click closes the menu. The
/// cancel key closes it too. A click or key that the menu swallowed keeps being swallowed until
/// it is released again, so the app below never sees half a click.
///
/// `isEngaged` tells the platform layer when to route events here first: while the menu is open,
/// and until every button and key it swallowed has been released.
public struct AppMenuTracker: Sendable {
    public let ring: AppMenuRing
    public private(set) var apps: MenuSlots<LauncherApp>
    /// Centre of the shown ring. `nil` while closed.
    public private(set) var center: GesturePoint?
    /// Direction of the icon under the pointer, `nil` if none. Only occupied slots.
    private var highlighted: MenuDirection?
    /// One bit per `PointerButton` whose down was swallowed and whose up has not arrived yet.
    private var heldButtons: UInt8
    private var isCancelKeyHeld: Bool

    public init(apps: MenuSlots<LauncherApp> = .empty, ring: AppMenuRing = .standard) {
        self.ring = ring
        self.apps = apps
        self.center = nil
        self.highlighted = nil
        self.heldButtons = 0
        self.isCancelKeyHeld = false
    }

    public var isOpen: Bool { center != nil }

    /// Open, or a swallowed button press or cancel key has not been released yet.
    public var isEngaged: Bool { center != nil || heldButtons != 0 || isCancelKeyHeld }

    /// Opens the ring centered on `center`. Returns `.none` and stays closed if no app is
    /// configured or `center` is not finite.
    public mutating func open(at center: GesturePoint) -> AppMenuFeedback {
        guard !apps.isEmpty, center.x.isFinite, center.y.isFinite else { return .none }
        self.center = center
        highlighted = nil
        // A new open means a cancel key hold from before has ended (its up may have been lost);
        // a stale hold would swallow every Escape press and keep the auxiliary tap installed.
        isCancelKeyHeld = false
        return .show(apps, center: center)
    }

    /// Replaces the configured apps. An open menu closes (held buttons stay swallowed) and
    /// returns `.hide`, so the panel never shows outdated icons.
    public mutating func setApps(_ apps: MenuSlots<LauncherApp>) -> AppMenuFeedback {
        self.apps = apps
        return dismiss()
    }

    /// The icon under the pointer, `nil` if none or while closed.
    public var highlightedDirection: MenuDirection? { highlighted }

    /// Processes a pointer move while the menu is open (no button pressed). Returns
    /// `.highlight` when the icon under the pointer changed and `.none` otherwise, so the caller
    /// redraws only on a change. Empty slots, the dead zone and the outside highlight nothing.
    /// Never swallows the event. O(1), no allocation.
    public mutating func hover(at point: GesturePoint) -> AppMenuFeedback {
        guard let center else { return .none }
        let direction = ring.direction(at: point, center: center).flatMap { apps[$0] == nil ? nil : $0 }
        guard direction != highlighted else { return .none }
        highlighted = direction
        return .highlight(direction)
    }

    /// Processes one pointer event of any button.
    public mutating func handle(_ event: PointerEvent) -> AppMenuOutcome {
        guard isEngaged else { return .notHandled }
        let button = event.button
        switch event.phase {
        case .down:
            guard let center else {
                // A down while the menu is closed starts something else. A stale hold (lost up) ends here.
                clearHold(button)
                return .notHandled
            }
            let selection = button == .primary
                ? ring.direction(at: event.point, center: center).flatMap { apps[$0] }
                : nil
            self.center = nil
            highlighted = nil
            setHold(button)
            return AppMenuOutcome(disposition: .suppress, feedback: .hide, selection: selection)
        case .dragged:
            if isHeld(button) { return AppMenuOutcome(disposition: .suppress) }
            return isOpen ? AppMenuOutcome(disposition: .passThrough) : .notHandled
        case .up:
            if isHeld(button) {
                clearHold(button)
                return AppMenuOutcome(disposition: .suppress)
            }
            return isOpen ? AppMenuOutcome(disposition: .passThrough) : .notHandled
        }
    }

    /// Processes the platform's cancel key (macOS: Escape without ⌘, ⌥ or ⌃).
    public mutating func handleCancelKey(isDown: Bool) -> AppMenuOutcome {
        if isDown {
            if isCancelKeyHeld { return AppMenuOutcome(disposition: .suppress) } // auto-repeat
            guard isOpen else { return .notHandled }
            center = nil
            highlighted = nil
            isCancelKeyHeld = true
            return AppMenuOutcome(disposition: .suppress, feedback: .hide)
        }
        guard isCancelKeyHeld else { return .notHandled }
        isCancelKeyHeld = false
        return AppMenuOutcome(disposition: .suppress)
    }

    /// Closes the menu (e.g. on an app switch) but keeps swallowing held buttons and keys until
    /// they are released. Returns `.hide` if the menu was open.
    public mutating func dismiss() -> AppMenuFeedback {
        guard isOpen else { return .none }
        center = nil
        highlighted = nil
        return .hide
    }

    /// Drops everything (hook disabled or stopped). Returns `.hide` if the menu was open. Later
    /// events are `.notHandled`.
    public mutating func cancel() -> AppMenuFeedback {
        let wasOpen = isOpen
        center = nil
        highlighted = nil
        heldButtons = 0
        isCancelKeyHeld = false
        return wasOpen ? .hide : .none
    }

    // MARK: - State helpers

    private static func bit(_ button: PointerButton) -> UInt8 {
        switch button {
        case .primary: 1 << 0
        case .secondary: 1 << 1
        case .other: 1 << 2
        }
    }

    private func isHeld(_ button: PointerButton) -> Bool { heldButtons & Self.bit(button) != 0 }
    private mutating func setHold(_ button: PointerButton) { heldButtons |= Self.bit(button) }
    private mutating func clearHold(_ button: PointerButton) { heldButtons &= ~Self.bit(button) }
}
