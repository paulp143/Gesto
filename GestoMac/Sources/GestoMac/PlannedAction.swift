/// A global action from `gesto_features.md` that Gesto cannot perform yet (issue #56). Shown
/// in the overview as planned, without gesture and switch; never resolved or performed.
struct PlannedAction: Identifiable, Equatable, Sendable {
    /// Stable English identifier; becomes the `GestureAction` raw value once implemented.
    let id: String
    /// German display name.
    let title: String
    /// Intended shortcut, or `nil` if the action is no keyboard shortcut (media keys, app menu).
    let shortcutText: String?

    /// Order follows `gesto_features.md`. "Quit app" (⌘Q) is an open decision and therefore
    /// missing; "reload" belongs to app profiles. Remove an entry when its `GestureAction`
    /// case lands; `PlannedActionTests` fails until then.
    static let catalog: [PlannedAction] = [
        PlannedAction(id: "openAppMenu", title: "App-Menü öffnen", shortcutText: nil),
        PlannedAction(id: "newWindow", title: "Neues Fenster", shortcutText: "⌘N"),
        PlannedAction(id: "save", title: "Speichern", shortcutText: "⌘S"),
        PlannedAction(id: "selectAll", title: "Alles auswählen", shortcutText: "⌘A"),
        PlannedAction(id: "copy", title: "Kopieren", shortcutText: "⌘C"),
        PlannedAction(id: "paste", title: "Einfügen", shortcutText: "⌘V"),
        PlannedAction(id: "cut", title: "Ausschneiden", shortcutText: "⌘X"),
        PlannedAction(id: "find", title: "Suchen", shortcutText: "⌘F"),
        PlannedAction(id: "toggleFullScreen", title: "Vollbild umschalten", shortcutText: "⌃⌘F"),
        PlannedAction(id: "lockScreen", title: "Bildschirm sperren", shortcutText: "⌃⌘Q"),
        PlannedAction(id: "mediaPlayPause", title: "Wiedergabe/Pause", shortcutText: nil),
        PlannedAction(id: "mediaNextTrack", title: "Nächster Titel", shortcutText: nil),
    ]
}
