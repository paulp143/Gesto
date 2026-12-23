import GestoAgentProtocol
import GestoCore

extension OverlayStyleMessage {
    /// The message for `settings` (issue #177): positions as per mille, the accent colour as `nil`.
    public init(_ settings: GestoSettings) {
        self.init(
            hud: Self.anchor(settings.hudPosition),
            helpBar: Self.anchor(settings.helpBarPosition),
            trailWidth: settings.trailStyle.width,
            trailColor: Self.number(settings.trailStyle.color)
        )
    }

    private static func anchor(_ position: OverlayPosition) -> Anchor {
        switch position {
        case .pointer: .pointer
        case .screen(let point): .screen(xPermille: point.x, yPermille: point.y)
        }
    }

    private static func number(_ color: TrailColor) -> UInt32? {
        guard case .rgb(let value) = color else { return nil }
        return value & 0xFFFFFF
    }
}

extension TrailEffectsMessage {
    /// The message for `settings` (issue #350).
    public init(_ settings: GestoSettings) {
        self.init(
            showsGlow: settings.trailEffects.showsGlow,
            showsArrow: settings.trailEffects.showsArrow,
            arrowPercent: settings.trailEffects.arrowScalePercent
        )
    }
}

/// Integer rectangle in X11 device pixels.
public struct DeviceRect: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Placement of the agent's windows (issue #177). The agent only measures, maps and moves windows; where
/// they go is `OverlayPlacement` from GestoCore, the same function the macOS overlays use.
public enum AgentOverlayLayout {
    /// The accent colour of the trail on Linux (GNOME blue), used when the setting is "accent".
    public static let defaultTrailColor: UInt32 = 0x3584E4

    /// The position an anchor on the wire stands for.
    public static func position(_ anchor: OverlayStyleMessage.Anchor) -> OverlayPosition {
        switch anchor {
        case .pointer: .pointer
        case .screen(let x, let y): .screen(RelativePoint(x: x, y: y))
        }
    }

    /// Device-pixel origin of a window of `width` × `height` on `workArea` (the monitor without panels).
    /// The margin and the pointer offset are logical lengths, so they are multiplied by `scale` (the
    /// monitor's scale factor; a value below 1 counts as 1), or they would halve on a HiDPI screen.
    /// `pointer` is the pointer in device pixels; `nil` falls back to bottom center.
    public static func origin(
        anchor: OverlayStyleMessage.Anchor,
        width: Int,
        height: Int,
        pointer: (x: Int, y: Int)?,
        workArea: DeviceRect,
        scale: Int
    ) -> (x: Int, y: Int) {
        let factor = Double(max(scale, 1))
        let origin = OverlayPlacement.origin(
            for: position(anchor),
            width: Double(width),
            height: Double(height),
            pointer: pointer.map { OverlayPoint(x: Double($0.x), y: Double($0.y)) },
            in: OverlayRect(
                x: Double(workArea.x),
                y: Double(workArea.y),
                width: Double(workArea.width),
                height: Double(workArea.height)
            ),
            margin: OverlayPlacement.margin * factor,
            pointerOffset: OverlayPlacement.pointerOffset * factor
        )
        return (Int(origin.x), Int(origin.y))
    }
}

/// Sends `overlay-style` and `trail-effects` to the agent, each only when it changed (issues #177, #350). Settings
/// changes are rare, so this costs nothing while the mouse moves.
@MainActor
public final class OverlayStylePresenter {
    /// Set once the agent reports it can draw (`ready(hud: true)`). Off: nothing is sent.
    public var isEnabled = false

    private let send: @MainActor (DaemonToAgent) -> Void
    /// The style of the latest settings, sent or not; the agent gets it when it becomes ready.
    private var latest: OverlayStyleMessage?
    private var latestEffects: TrailEffectsMessage?
    /// What the agent knows, to skip a message that changes nothing.
    private var sent: OverlayStyleMessage?
    private var sentEffects: TrailEffectsMessage?

    public init(send: @escaping @MainActor (DaemonToAgent) -> Void) {
        self.send = send
    }

    /// Derives the style from `settings` and sends it if it differs from the one the agent has.
    public func apply(_ settings: GestoSettings) {
        let message = OverlayStyleMessage(settings)
        let effects = TrailEffectsMessage(settings)
        latest = message
        latestEffects = effects
        guard isEnabled else { return }
        if message != sent {
            sent = message
            send(.overlayStyle(message))
        }
        if effects != sentEffects {
            sentEffects = effects
            send(.trailEffects(effects))
        }
    }

    /// The agent (re)started and reported ready: it knows nothing yet, so send the style again, or the
    /// default if no settings arrived before.
    public func agentReady() {
        guard isEnabled else { return }
        let message = latest ?? .default
        let effects = latestEffects ?? TrailEffectsMessage(.default)
        sent = message
        sentEffects = effects
        send(.overlayStyle(message))
        send(.trailEffects(effects))
    }
}

/// Recognizer parameters of the daemon (issue #177).
public enum LinuxRecognizerSettings {
    /// Raw evdev counts per pixel of the tolerance setting: 20 px = 80 counts, the daemon's old default.
    /// An approximation: pointer acceleration makes the real distance on screen depend on speed.
    public static let countsPerPoint: Double = 4

    /// The tolerance of `settings` in counts. `overrideCounts` (from `--segment-length`) wins.
    public static func configuration(for settings: GestoSettings, overrideCounts: Double?) -> RecognizerConfiguration {
        RecognizerConfiguration(
            minimumSegmentLength: overrideCounts ?? Double(settings.directionTolerance) * countsPerPoint
        )
    }
}

/// Coalesces trail ticks to at most one per `minimumInterval` of kernel time (issue #177). It is driven by
/// the timestamps of the input events themselves: there is no timer, and an idle mouse costs nothing.
public struct TrailTickThrottle: Sendable {
    public static let minimumInterval: Double = 0.016

    private var lastEmitted: Double?

    public init() {}

    /// `true` on the first call after `init` or `reset()`, when `timestamp` is at least `minimumInterval`
    /// after the last `true`, or when `timestamp` went backwards (a device with another clock).
    public mutating func shouldEmit(at timestamp: Double) -> Bool {
        // A tolerance of a nanosecond keeps 1.016 − 1.0 from falling just below 0.016 in floating point.
        guard let last = lastEmitted, timestamp >= last,
              timestamp - last < Self.minimumInterval - 1e-9 else {
            lastEmitted = timestamp
            return true
        }
        return false
    }

    /// Forgets the last tick, so the first movement of the next stroke draws at once.
    public mutating func reset() {
        lastEmitted = nil
    }
}
