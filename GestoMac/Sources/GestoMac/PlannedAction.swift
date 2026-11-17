/// A global action from `gesto_features.md` that Gesto cannot perform yet (issue #56). Shown
/// in the overview as planned, without gesture and switch; never resolved or performed.
struct PlannedAction: Identifiable, Equatable, Sendable {
    /// Stable English identifier; becomes the `GestureAction` raw value once implemented.
    let id: String
    /// German display name.
    let title: String
    /// Intended shortcut, or `nil` if the action is no keyboard shortcut (media keys, app menu).
    let shortcutText: String?

    /// Order follows `gesto_features.md`. "Quit app" (⌘Q) is the built-in action `quitApp`
    /// (issue #77) and therefore missing; "reload" belongs to app profiles. Remove an entry when its `GestureAction`
    /// case lands; `PlannedActionTests` fails until then.
    static let catalog: [PlannedAction] = [
        PlannedAction(id: "toggleFullScreen", title: "Vollbild umschalten", shortcutText: "⌃⌘F"),
        PlannedAction(id: "lockScreen", title: "Bildschirm sperren", shortcutText: "⌃⌘Q"),
        PlannedAction(id: "mediaNextTrack", title: "Nächster Titel", shortcutText: nil),
    ]
}
