/// Visible change of the app menu panel caused by one event.
public enum AppMenuFeedback: Sendable, Equatable {
    case none
    /// Show the ring with `apps`, centered on `center` (already clamped to the screen by the platform layer).
    case show(MenuSlots<LauncherApp>, center: GesturePoint)
    case hide
}

/// Everything the platform layer needs after one event: what to do with it, what to show, and the
/// app to launch if the event selected one.
public struct AppMenuOutcome: Sendable, Equatable {
    public let disposition: MenuEventDisposition
    public let feedback: AppMenuFeedback
    /// Set only on the click that hit an occupied slot; the menu is already closed then.
    public let selection: LauncherApp?

    /// The menu is not involved in the event.
    public static let notHandled = AppMenuOutcome(disposition: .notHandled)

    public init(disposition: MenuEventDisposition, feedback: AppMenuFeedback = .none, selection: LauncherApp? = nil) {
        self.disposition = disposition
        self.feedback = feedback
        self.selection = selection
    }
}
