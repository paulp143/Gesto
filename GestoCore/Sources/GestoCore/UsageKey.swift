/// One counter key: a day, the drawn gesture, the performed action and where it happened (issue #215).
public struct UsageKey: Hashable, Sendable {
    public let day: UsageDay
    /// `Gesture.empty` for ring launches.
    public let gesture: Gesture
    public let action: UsageAction
    public let bundleIdentifier: String?

    public init(day: UsageDay, gesture: Gesture, action: UsageAction, bundleIdentifier: String?) {
        self.day = day
        self.gesture = gesture
        self.action = action
        self.bundleIdentifier = bundleIdentifier
    }
}

/// Where a gesture happened, read on the main actor when it is recorded.
public struct UsageContext: Sendable, Equatable {
    public var bundleIdentifier: String?

    public init(bundleIdentifier: String?) {
        self.bundleIdentifier = bundleIdentifier
    }
}
