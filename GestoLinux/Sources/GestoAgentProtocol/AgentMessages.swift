/// One row of the help bar: a gesture as arrows and the title of its action.
public struct HelpBarRow: Equatable, Sendable {
    public let arrows: String
    public let label: String

    public init(arrows: String, label: String) {
        self.arrows = arrows
        self.label = label
    }
}

/// What the tray icon shows.
public enum TrayState: Equatable, Sendable {
    case running
    case paused
    /// A problem the user must see (the text names it); the icon asks for attention.
    case attention(String)
}

/// Messages from the daemon to the agent (issue #172): what to draw and report.
public enum DaemonToAgent: Equatable, Sendable {
    /// The stroke left the click radius: show the HUD at the pointer.
    case hudShow
    /// Arrows so far and the action they would trigger; an empty label shows none.
    case hudUpdate(arrows: String, label: String)
    case hudHide
    /// A short message in the HUD that disappears after the given milliseconds.
    case hudText(String, milliseconds: Int)
    case helpBar(title: String, rows: [HelpBarRow], seconds: Int)
    case helpBarHide
    case tray(TrayState)
    /// A desktop notification.
    case problem(title: String, body: String)
}

/// Messages from the agent to the daemon.
public enum AgentToDaemon: Equatable, Sendable {
    /// The agent is up. `hud` says whether it can show the HUD and the help bar (X11 only).
    case ready(hud: Bool)
    case openSettings
    case togglePause
    case quit
}
