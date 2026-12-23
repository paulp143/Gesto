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

/// Overlay settings the agent needs (issue #177). Pure data: this module imports nothing, so positions are
/// per mille and the colour is a plain 24 bit number; the daemon derives it from `GestoSettings`.
public struct OverlayStyleMessage: Equatable, Sendable {
    /// Where an overlay appears.
    public enum Anchor: Equatable, Sendable {
        /// HUD: where the stroke started. Help bar: where the pointer is when it appears.
        case pointer
        /// A point on the visible area of the monitor, in per mille (0 = left/top, 1000 = right/bottom).
        case screen(xPermille: Int, yPermille: Int)
    }

    /// Largest per-mille value on the wire.
    public static let maximumPermille = 1000
    /// Sanity range of the line width on the wire; GestoCore clamps tighter (1...12).
    public static let widthRange: ClosedRange<Int> = 1...32
    /// Bottom center for both overlays, a 4 px line in the accent colour: the defaults of `GestoSettings`.
    public static let `default` = OverlayStyleMessage(
        hud: .screen(xPermille: 500, yPermille: 1000),
        helpBar: .screen(xPermille: 500, yPermille: 1000),
        trailWidth: 4,
        trailColor: nil
    )

    public let hud: Anchor
    public let helpBar: Anchor
    public let trailWidth: Int
    /// 0xRRGGBB; `nil` means the platform accent colour.
    public let trailColor: UInt32?

    public init(hud: Anchor, helpBar: Anchor, trailWidth: Int, trailColor: UInt32?) {
        self.hud = hud
        self.helpBar = helpBar
        self.trailWidth = trailWidth
        self.trailColor = trailColor
    }
}

/// Glow and arrow of the trail (issue #350), sent on their own so that a receiver that does not know them keeps
/// drawing as before. The daemon derives it from `GestoSettings.trailEffects`.
public struct TrailEffectsMessage: Equatable, Sendable {
    /// What a receiver draws until it is told otherwise: no glow, no arrow.
    public static let none = TrailEffectsMessage(showsGlow: false, showsArrow: false, arrowPercent: 100)
    /// Arrow sizes on the wire, the range of GestoCore's `TrailEffects`.
    public static let arrowPercentRange: ClosedRange<Int> = 50...200

    public let showsGlow: Bool
    public let showsArrow: Bool
    public let arrowPercent: Int

    public init(showsGlow: Bool, showsArrow: Bool, arrowPercent: Int) {
        self.showsGlow = showsGlow
        self.showsArrow = showsArrow
        self.arrowPercent = arrowPercent
    }
}

/// One search menu row on the wire (issue #230). No ids: the agent answers with the row index or the query.
public struct SearchMenuItem: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A web search; the template has `%s` where the query goes (validated by the daemon).
        case web(urlTemplate: String)
        /// The Files (Nautilus) window.
        case files
    }

    /// Most rows a menu holds, as in `SearchMenuEntry.maximumCount`.
    public static let maximumCount = 16

    public let title: String
    public let kind: Kind

    public init(title: String, kind: Kind) {
        self.title = title
        self.kind = kind
    }
}

/// One function menu row on the wire (issue #318). Display only: the daemon keeps the shortcut.
public struct FunctionMenuItem: Equatable, Sendable {
    /// Most rows a menu holds, as in `FunctionMenuEntry.maximumCount` (checked in GestoLinuxKitTests).
    public static let maximumCount = 20

    /// GTK icon name; empty for no icon.
    public let iconName: String
    /// Never empty.
    public let title: String
    /// Shortcut text such as "Ctrl+R"; may be empty.
    public let shortcutLabel: String

    public init(iconName: String, title: String, shortcutLabel: String) {
        self.iconName = iconName
        self.title = title
        self.shortcutLabel = shortcutLabel
    }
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
    /// The right button went down and was swallowed: the agent samples the pointer as the start of the trail
    /// and of a HUD "at the pointer" (issue #177).
    case strokeBegin
    /// Draw the trail up to the current pointer. Coalesced by the daemon to at most one per 16 ms
    /// (issue #177).
    case trailPoint
    /// Overlay settings; sent when they change and after the agent became ready (issue #177).
    /// Glow and arrow of the trail (issue #350); follows `overlayStyle`.
    case trailEffects(TrailEffectsMessage)
    case overlayStyle(OverlayStyleMessage)
    /// The "check for updates" setting; sent when it changes and after the agent became ready (issue #207).
    /// The daemon only passes the flag on; the update helper that the agent starts does the network work.
    case updateSetting(enabled: Bool)
    /// Read PRIMARY, then show these rows at the pointer (issue #230). Nothing happens without a selection.
    case searchMenuOpen([SearchMenuItem])
    /// Close the menu, cancel a pending read and drop the query.
    case searchMenuClose
    /// Open a new Files window now; the daemon waits for it to become active.
    case launchFiles
    /// Show the function menu at the pointer (issue #318). `id` identifies this menu in the answer.
    case functionMenuOpen(id: Int, items: [FunctionMenuItem])
    /// Close the function menu without a choice.
    case functionMenuClose
    /// Start (`true`) or stop (`false`) reading the page of a Chromium browser (issue #336). Nothing is read, and no
    /// connection to the accessibility bus exists, until the daemon asks. Every `true` is answered with a report.
    /// `number` counts the questions of the daemon; every report carries the number of the last question, and the
    /// daemon takes only the reports of its current number, so an old answer cannot block a new window.
    case pageWatch(enabled: Bool, number: Int)
    /// The same question while the window in front did not change (a press was let through on a blocked page). It
    /// is answered like `pageWatch(enabled: true, …)` and counts in the same numbers, but the agent may keep the page
    /// it read before, which a new `pageWatch` makes it forget.
    case pageRecheck(number: Int)
}

/// Messages from the agent to the daemon.
public enum AgentToDaemon: Equatable, Sendable {
    /// The agent is up. `hud` says whether it can show the HUD and the help bar (X11 only); `trail` whether it
    /// can also draw the trail line (issue #177: needs a 32-bit visual and the XShape extension). An older
    /// agent sends only `hud`, which reads as `trail: false`.
    case ready(hud: Bool, trail: Bool)
    case openSettings
    case togglePause
    case quit
    /// The „Dateien" row was chosen. The only message that carries the selected text.
    case searchFiles(query: String)
    /// The Files window could not be started.
    case filesLaunchFailed
    /// The function menu row `index` of menu `id` was chosen (issue #318). The daemon checks both.
    case functionMenuChoose(id: Int, index: Int)
    /// The page that the browser shows: its host and path, never the query or the fragment (issue #336). The path is
    /// `""` for the root page. Only while the daemon asked for it with `pageWatch(enabled: true, …)`; `number` is the
    /// one of the last question.
    case page(number: Int, host: String, path: String)
    /// There is no page to report: not readable, not a web page, or the read failed. Always means "allowed".
    case pageNone(number: Int)
}
