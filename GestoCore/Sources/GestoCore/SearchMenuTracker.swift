/// What the search menu shows: the enabled entries and the query they search for (issue #229).
/// The query exists only while the menu is open; the tracker drops it on every close.
public struct SearchMenuContent: Sendable, Equatable {
    /// Enabled entries in list order, at most `SearchMenuEntry.maximumCount`.
    public let entries: [SearchMenuEntry]
    public let query: SearchQuery

    /// `nil` if no entry is enabled.
    public init?(entries: [SearchMenuEntry], query: SearchQuery) {
        let enabled = Array(entries.filter(\.isEnabled).prefix(SearchMenuEntry.maximumCount))
        guard !enabled.isEmpty else { return nil }
        self.entries = enabled
        self.query = query
    }

    public var titles: [String] { entries.map(\.title) }
}

/// The entry the user clicked, with the query to search for.
public struct SearchMenuSelection: Sendable, Equatable {
    public let entry: SearchMenuEntry
    public let query: SearchQuery

    public init(entry: SearchMenuEntry, query: SearchQuery) {
        self.entry = entry
        self.query = query
    }
}

/// Visible change of the search menu caused by one event.
public enum SearchMenuFeedback: Sendable, Equatable {
    case none
    /// Show the block with `titles`, its top-left corner at `origin`.
    case show(titles: [String], origin: GesturePoint)
    /// The highlighted row changed (`nil` = none).
    case highlight(Int?)
    case hide
}

/// Everything the platform layer needs after one event (issue #229).
public struct SearchMenuOutcome: Sendable, Equatable {
    public let disposition: MenuEventDisposition
    public let feedback: SearchMenuFeedback
    /// Set only on the click that hit a row; the menu is already closed then.
    public let selection: SearchMenuSelection?

    /// The menu is not involved in the event.
    public static let notHandled = SearchMenuOutcome(disposition: .notHandled)

    public init(
        disposition: MenuEventDisposition,
        feedback: SearchMenuFeedback = .none,
        selection: SearchMenuSelection? = nil
    ) {
        self.disposition = disposition
        self.feedback = feedback
        self.selection = selection
    }
}

/// Platform-independent state machine of the search menu. Same rules as `AppMenuTracker`: a
/// primary click on a row selects it, every click closes the menu, Escape closes it, and a swallowed
/// press or key stays swallowed until released. O(1) per event, no allocation.
public struct SearchMenuTracker: Sendable {
    public let layout: SearchMenuLayout
    /// Content of the open menu. `nil` while closed; dropped on every close.
    private var content: SearchMenuContent?
    /// Top-left corner of the shown block. Meaningful only while open.
    private var origin: GesturePoint?
    /// Row under the pointer, `nil` if none.
    public private(set) var highlightedRow: Int?
    /// Swallowed presses and the cancel key that wait for their release.
    private var hold: MenuPressHold

    public init(layout: SearchMenuLayout = .standard) {
        self.layout = layout
        self.content = nil
        self.origin = nil
        self.highlightedRow = nil
        self.hold = MenuPressHold()
    }

    public var isOpen: Bool { content != nil }

    /// Open, or a swallowed press or cancel key has not been released yet.
    public var isEngaged: Bool { isOpen || hold.isActive }

    /// Opens the block with its top-left corner at `origin`. Returns `.none` and stays closed for
    /// a non-finite origin.
    public mutating func open(_ content: SearchMenuContent, at origin: GesturePoint) -> SearchMenuFeedback {
        guard origin.x.isFinite, origin.y.isFinite else { return .none }
        self.content = content
        self.origin = origin
        highlightedRow = nil
        // A new open ends a cancel key hold from before (its up may have been lost), as in AppMenuTracker.
        hold.isCancelKeyHeld = false
        return .show(titles: content.titles, origin: origin)
    }

    /// Processes a pointer move while the menu is open. Returns `.highlight` only when the row
    /// under the pointer changed, otherwise `.none`. Never swallows the event.
    public mutating func hover(at point: GesturePoint) -> SearchMenuFeedback {
        guard let content, let origin else { return .none }
        let row = layout.row(at: point, origin: origin, rowCount: content.entries.count)
        guard row != highlightedRow else { return .none }
        highlightedRow = row
        return .highlight(row)
    }

    /// Processes one pointer event of any button.
    public mutating func handle(_ event: PointerEvent) -> SearchMenuOutcome {
        guard isEngaged else { return .notHandled }
        let button = event.button
        switch event.phase {
        case .down:
            guard let content, let origin else {
                // A down while closed starts something else. A stale hold (lost up) ends here.
                hold.release(button)
                return .notHandled
            }
            let row = event.button == .primary
                ? layout.row(at: event.point, origin: origin, rowCount: content.entries.count)
                : nil
            let selection = row.map { SearchMenuSelection(entry: content.entries[$0], query: content.query) }
            close()
            hold.hold(button)
            return SearchMenuOutcome(disposition: .suppress, feedback: .hide, selection: selection)
        case .dragged:
            if hold.isHeld(button) { return SearchMenuOutcome(disposition: .suppress) }
            return isOpen ? SearchMenuOutcome(disposition: .passThrough) : .notHandled
        case .up:
            if hold.isHeld(button) {
                hold.release(button)
                return SearchMenuOutcome(disposition: .suppress)
            }
            return isOpen ? SearchMenuOutcome(disposition: .passThrough) : .notHandled
        }
    }

    /// Processes the platform's cancel key (macOS: Escape without ⌘, ⌥ or ⌃).
    public mutating func handleCancelKey(isDown: Bool) -> SearchMenuOutcome {
        if isDown {
            if hold.isCancelKeyHeld { return SearchMenuOutcome(disposition: .suppress) } // auto-repeat
            guard isOpen else { return .notHandled }
            close()
            hold.isCancelKeyHeld = true
            return SearchMenuOutcome(disposition: .suppress, feedback: .hide)
        }
        guard hold.isCancelKeyHeld else { return .notHandled }
        hold.isCancelKeyHeld = false
        return SearchMenuOutcome(disposition: .suppress)
    }

    /// Closes the menu (e.g. on an app switch) but keeps swallowing held presses until released.
    /// Returns `.hide` if the menu was open.
    public mutating func dismiss() -> SearchMenuFeedback {
        guard isOpen else { return .none }
        close()
        return .hide
    }

    /// Drops everything (hook disabled or stopped). Returns `.hide` if the menu was open.
    public mutating func cancel() -> SearchMenuFeedback {
        let wasOpen = isOpen
        close()
        hold.reset()
        return wasOpen ? .hide : .none
    }

    /// Closes the block and drops the query.
    private mutating func close() {
        content = nil
        origin = nil
        highlightedRow = nil
    }
}
