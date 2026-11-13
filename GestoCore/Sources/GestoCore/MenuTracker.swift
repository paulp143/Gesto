/// Platform-independent app-menu state machine (issues #21, #24). O(1) per event, no allocation.
///
/// The platform layer opens the menu with `open(at:)` after the opening gesture ended. While the
/// menu is open, the next secondary-button drag selects a slot by direction (measured from the
/// drag's down point with `MenuDirectionClassifier`); releasing fires the slot's action or opens
/// its submenu. A release below the minimum length, a click with another button and the cancel
/// key close the menu.
///
/// `isEngaged` tells the platform layer when to route events here first: while the menu is open,
/// and until every button and key it swallowed has been released again.
public struct MenuTracker: Sendable {
    public let layout: MenuLayout
    public let classifier: MenuDirectionClassifier

    private enum ScreenID: Sendable, Equatable {
        case root
        /// The submenu of the root slot in this direction.
        case submenu(MenuDirection)
    }

    private var screen: ScreenID?
    /// Where the panel was shown; submenus appear at the same place.
    private var anchor: GesturePoint
    /// Down point of the current selection drag. `nil` before the first down.
    private var dragOrigin: GesturePoint?
    private var highlighted: MenuDirection?
    /// One bit per `PointerButton` whose down was swallowed and whose up has not arrived yet.
    private var heldButtons: UInt8
    private var isCancelKeyHeld: Bool

    public init(layout: MenuLayout, classifier: MenuDirectionClassifier = MenuDirectionClassifier()) {
        self.layout = layout
        self.classifier = classifier
        self.screen = nil
        self.anchor = GesturePoint(x: 0, y: 0, timestamp: 0)
        self.dragOrigin = nil
        self.highlighted = nil
        self.heldButtons = 0
        self.isCancelKeyHeld = false
    }

    public var isOpen: Bool { screen != nil }

    /// Open, or a swallowed button press or cancel key has not been released yet.
    public var isEngaged: Bool { screen != nil || heldButtons != 0 || isCancelKeyHeld }

    public var highlightedDirection: MenuDirection? { highlighted }

    /// The page the panel shows, `nil` while closed.
    public var currentScreen: MenuScreen? {
        switch screen {
        case nil:
            return nil
        case .root?:
            return .root(layout.root)
        case .submenu(let direction)?:
            if case .submenu(let submenu)? = layout.root[direction] { return .submenu(submenu) }
            return nil
        }
    }

    /// Opens the root page at `anchor`. Returns `.none` and stays closed if the layout is empty or
    /// `anchor` is not finite.
    public mutating func open(at anchor: GesturePoint) -> MenuFeedback {
        guard !layout.isEmpty, anchor.x.isFinite, anchor.y.isFinite else { return .none }
        screen = .root
        self.anchor = anchor
        dragOrigin = nil
        highlighted = nil
        // A new open means a cancel key hold from before has ended (its up may have been lost);
        // a stale hold would swallow every Escape press and keep the auxiliary tap installed.
        isCancelKeyHeld = false
        return .show(.root(layout.root), anchor: anchor)
    }

    /// Processes one pointer event of any button.
    public mutating func handle(_ event: PointerEvent) -> MenuOutcome {
        guard isEngaged else { return .notHandled }
        switch event.button {
        case .secondary:
            return handleSecondary(event)
        case .primary, .other:
            return handleOtherButton(event)
        }
    }

    /// Processes the platform's cancel key (macOS: Escape without ⌘, ⌥ or ⌃).
    public mutating func handleCancelKey(isDown: Bool) -> MenuOutcome {
        if isDown {
            if isCancelKeyHeld { return MenuOutcome(disposition: .suppress) } // auto-repeat
            guard isOpen else { return .notHandled }
            closeKeepingHolds()
            isCancelKeyHeld = true
            return MenuOutcome(disposition: .suppress, feedback: .hide)
        }
        guard isCancelKeyHeld else { return .notHandled }
        isCancelKeyHeld = false
        return MenuOutcome(disposition: .suppress)
    }

    /// Closes the menu (e.g. on an app switch) but keeps swallowing held buttons and keys until
    /// they are released. Returns `.hide` if the menu was open.
    public mutating func dismiss() -> MenuFeedback {
        guard isOpen else { return .none }
        closeKeepingHolds()
        return .hide
    }

    /// Drops everything (hook disabled or stopped). Returns `.hide` if the menu was open. Later
    /// events are `.notHandled`.
    public mutating func cancel() -> MenuFeedback {
        let wasOpen = isOpen
        closeKeepingHolds()
        heldButtons = 0
        isCancelKeyHeld = false
        return wasOpen ? .hide : .none
    }

    // MARK: - Secondary button (selection drag)

    private mutating func handleSecondary(_ event: PointerEvent) -> MenuOutcome {
        let point = event.point
        switch event.phase {
        case .down:
            guard isOpen else {
                // A down while the menu is closed starts a new gesture stroke. A stale hold (lost up) ends here.
                clearHold(.secondary)
                return .notHandled
            }
            setHold(.secondary)
            dragOrigin = (point.x.isFinite && point.y.isFinite) ? point : nil
            let hadHighlight = highlighted != nil
            highlighted = nil
            return MenuOutcome(disposition: .suppress, feedback: hadHighlight ? .highlight(nil) : .none)

        case .dragged:
            guard isOpen else {
                return isHeld(.secondary) ? MenuOutcome(disposition: .suppress) : .notHandled
            }
            guard let origin = dragOrigin, point.x.isFinite, point.y.isFinite else {
                return MenuOutcome(disposition: .suppress)
            }
            let direction = classifier.classify(from: origin, to: point, previous: highlighted)
            guard direction != highlighted else { return MenuOutcome(disposition: .suppress) }
            highlighted = direction
            return MenuOutcome(disposition: .suppress, feedback: .highlight(direction))

        case .up:
            guard isOpen else {
                guard isHeld(.secondary) else { return .notHandled }
                clearHold(.secondary)
                return MenuOutcome(disposition: .suppress)
            }
            clearHold(.secondary)
            return release(at: point)
        }
    }

    /// Ends a selection drag and fires, opens or ignores the slot under the final direction.
    private mutating func release(at point: GesturePoint) -> MenuOutcome {
        let direction: MenuDirection?
        if let origin = dragOrigin {
            direction = classifier.classify(from: origin, to: point, previous: highlighted)
        } else {
            direction = nil
        }
        dragOrigin = nil
        let hadHighlight = highlighted != nil
        highlighted = nil

        guard let direction else {
            // Too short: a plain click. Nothing selected, the menu closes.
            screen = nil
            return MenuOutcome(disposition: .suppress, feedback: .hide)
        }
        switch slot(in: direction) {
        case nil:
            return MenuOutcome(disposition: .suppress, feedback: hadHighlight ? .highlight(nil) : .none)
        case .entry(let entry)?:
            screen = nil
            return MenuOutcome(disposition: .suppress, feedback: .hide, selection: entry.action)
        case .submenu(let submenu)?:
            screen = .submenu(direction)
            return MenuOutcome(disposition: .suppress, feedback: .show(.submenu(submenu), anchor: anchor))
        }
    }

    /// What the current page holds in `direction`.
    private func slot(in direction: MenuDirection) -> MenuSlot? {
        switch screen {
        case nil:
            return nil
        case .root?:
            return layout.root[direction]
        case .submenu(let parent)?:
            guard case .submenu(let submenu)? = layout.root[parent], let entry = submenu.entries[direction] else {
                return nil
            }
            return .entry(entry)
        }
    }

    // MARK: - Other buttons (close, then swallow the whole click)

    private mutating func handleOtherButton(_ event: PointerEvent) -> MenuOutcome {
        let button = event.button
        switch event.phase {
        case .down:
            guard isOpen else {
                clearHold(button)
                return .notHandled
            }
            closeKeepingHolds()
            setHold(button)
            return MenuOutcome(disposition: .suppress, feedback: .hide)
        case .dragged:
            if isHeld(button) { return MenuOutcome(disposition: .suppress) }
            return isOpen ? MenuOutcome(disposition: .passThrough) : .notHandled
        case .up:
            if isHeld(button) {
                clearHold(button)
                return MenuOutcome(disposition: .suppress)
            }
            return isOpen ? MenuOutcome(disposition: .passThrough) : .notHandled
        }
    }

    // MARK: - State helpers

    private mutating func closeKeepingHolds() {
        screen = nil
        dragOrigin = nil
        highlighted = nil
    }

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
