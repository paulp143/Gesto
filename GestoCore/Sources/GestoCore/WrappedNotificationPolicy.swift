/// The notification permission as the system reports it, without the system types (issue #219).
public enum NotificationAuthorization: Sendable, Equatable {
    case notDetermined
    case denied
    case authorized
}

/// What Gesto remembers about the Wrapped notification, stored as JSON in the defaults.
public struct WrappedNotificationState: Codable, Equatable, Sendable {
    /// The Wrapped year whose notification was delivered successfully.
    public var notifiedYear: Int?
    /// The Wrapped year in which the permission was asked, so it is asked once per year at most.
    public var permissionRequestedYear: Int?

    public init(notifiedYear: Int? = nil, permissionRequestedYear: Int? = nil) {
        self.notifiedYear = notifiedYear
        self.permissionRequestedYear = permissionRequestedYear
    }
}

/// The single action the coordinator should take now.
public enum WrappedNotificationStep: Equatable, Sendable {
    case none
    case requestPermission(year: Int)
    case notify(year: Int)
}

/// Decides when to ask for permission and when to post the Wrapped notification (issue #219).
/// Pure: the coordinator passes today, the stored state, whether the year has data, and the permission.
public enum WrappedNotificationPolicy {
    /// `hasData` must describe the year returned by `WrappedPeriod.notificationYear(on:)`.
    public static func step(
        today: UsageDay,
        state: WrappedNotificationState,
        hasData: Bool,
        authorization: NotificationAuthorization
    ) -> WrappedNotificationStep {
        let year = WrappedPeriod.notificationYear(on: today)
        guard hasData, (state.notifiedYear ?? .min) < year else { return .none }

        // The permission is asked from 1 November on, once per year, and only in that year's November or December.
        let inRequestWindow = today.year == year && today.month >= 11
        if authorization == .notDetermined, inRequestWindow, state.permissionRequestedYear != year {
            return .requestPermission(year: year)
        }
        // The notification belongs to 1 December to 31 January. A later catch-up would surprise the user,
        // while the Wrapped stays reachable from the menu for the whole year.
        let inNotifyWindow = (today.month == 12 && today.year == year) || (today.month == 1 && today.year == year + 1)
        guard inNotifyWindow else { return .none }

        switch authorization {
        case .authorized:
            return .notify(year: year)
        case .notDetermined, .denied:
            return .none
        }
    }
}
