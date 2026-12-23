import GestoAgentProtocol

/// Which program draws and shows menus in this session, and whether it can right now. The tray, notifications and
/// the update setting always belong to the agent.
public struct OverlayRouter: Sendable {
    public enum Target: Sendable {
        case agent, shell
    }

    public struct Readiness: Sendable, Equatable {
        /// The HUD.
        public var hud = false
        /// The trail line.
        public var trail = false
        /// The help bar and the menus; the same as the HUD unless said otherwise.
        public var menus = false

        public init(hud: Bool = false, trail: Bool = false, menus: Bool? = nil) {
            self.hud = hud
            self.trail = trail
            self.menus = menus ?? hud
        }
    }

    private let drawingTarget: Target
    private var agent = Readiness()
    private var shell = Readiness()

    /// `drawing` is fixed for the session.
    public init(drawing: Target) {
        drawingTarget = drawing
    }

    /// `true` if this was the drawing target and it can draw: it knows no overlay style yet, so send it.
    @discardableResult
    public mutating func setReadiness(_ readiness: Readiness, for target: Target) -> Bool {
        switch target {
        case .agent: agent = readiness
        case .shell: shell = readiness
        }
        return target == drawingTarget && readiness.hud
    }

    public func target(for message: DaemonToAgent) -> Target {
        switch message {
        // The page is read by the agent in either session; only the drawing may be done by the shell.
        case .tray, .problem, .updateSetting, .pageWatch, .pageRecheck:
            .agent
        case .hudShow, .hudUpdate, .hudHide, .hudText, .helpBar, .helpBarHide, .strokeBegin, .trailPoint,
             .overlayStyle, .trailEffects, .searchMenuOpen, .searchMenuClose, .launchFiles, .functionMenuOpen, .functionMenuClose:
            drawingTarget
        }
    }

    /// The readiness of the drawing target.
    public var drawing: Readiness {
        switch drawingTarget {
        case .agent: agent
        case .shell: shell
        }
    }
}
