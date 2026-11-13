/// What the platform layer must do with an event it passed to `MenuTracker`.
public enum MenuEventDisposition: Sendable, Equatable {
    /// The menu does not care; the caller hands the event to `StrokeTracker`.
    case notHandled
    /// Forward the event unchanged.
    case passThrough
    /// Drop the event.
    case suppress
}

/// Visible change of the menu panel caused by one event.
public enum MenuFeedback: Sendable, Equatable {
    case none
    /// Open the panel, or switch it to a submenu; the panel is centered on `anchor`.
    case show(MenuScreen, anchor: GesturePoint)
    /// The highlighted slot changed (`nil` = none).
    case highlight(MenuDirection?)
    case hide
}

/// Everything the platform layer needs after one event: what to do with it, what to show, and
/// the action to run if the event selected an entry.
public struct MenuOutcome: Sendable, Equatable {
    public let disposition: MenuEventDisposition
    public let feedback: MenuFeedback
    /// Set only on the release that selected an entry; the menu is already closed then.
    public let selection: MenuAction?

    /// The menu is not involved in the event.
    public static let notHandled = MenuOutcome(disposition: .notHandled)

    public init(disposition: MenuEventDisposition, feedback: MenuFeedback = .none, selection: MenuAction? = nil) {
        self.disposition = disposition
        self.feedback = feedback
        self.selection = selection
    }
}
