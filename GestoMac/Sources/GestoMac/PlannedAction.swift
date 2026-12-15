import GestoCore
/// A global action from `gesto_features.md` that Gesto cannot perform yet (issue #56). Shown
/// in the overview as planned, without gesture and switch; never resolved or performed.
struct PlannedAction: Identifiable, Equatable, Sendable {
    /// Stable English identifier; becomes the `GestureAction` raw value once implemented.
    let id: String
    /// Display name in the language of the UI.
    let title: String
    /// Intended shortcut, or `nil` if the action is no keyboard shortcut (media keys, app menu).
    let shortcutText: String?

    /// Order follows `gesto_features.md`. "Quit app" (⌘Q) is the built-in action `quitApp`
    /// (issue #77) and therefore missing; "reload" belongs to app profiles. Remove an entry when its `GestureAction`
    /// case lands; `PlannedActionTests` fails until then.
    static var catalog: [PlannedAction] { [
        PlannedAction(id: "toggleFullScreen", title: Localization.text(de: "Vollbild umschalten", en: "Toggle Full Screen"), shortcutText: "⌃⌘F"),
        PlannedAction(id: "lockScreen", title: Localization.text(de: "Bildschirm sperren", en: "Lock Screen"), shortcutText: "⌃⌘Q"),
        PlannedAction(id: "mediaNextTrack", title: Localization.text(de: "Nächster Titel", en: "Next Track"), shortcutText: nil),
    ] }
}
