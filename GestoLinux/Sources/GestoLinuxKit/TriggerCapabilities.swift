import GestoCore

/// The triggers a session can provide beyond a plain mouse button (which the evdev reader handles on its own).
public struct TriggerCapabilities: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// A mouse button together with modifiers.
    public static let modifiedButtons = TriggerCapabilities(rawValue: 1 << 0)
    /// A key alone and modifiers alone.
    public static let keys = TriggerCapabilities(rawValue: 1 << 1)
}

/// What the provider of the trigger capabilities can do right now.
public enum TriggerAvailability: Sendable, Equatable {
    /// A provider is installed but not connected (start, locked screen). Falls back without a problem report.
    case pending
    case available(TriggerCapabilities)
}

/// The trigger the daemon runs, and whether the user has to hear that it is not the chosen one.
public struct EffectiveTrigger: Sendable, Equatable {
    public let trigger: GestureTrigger
    public let reportsProblem: Bool

    public init(trigger: GestureTrigger, reportsProblem: Bool) {
        self.trigger = trigger
        self.reportsProblem = reportsProblem
    }
}
