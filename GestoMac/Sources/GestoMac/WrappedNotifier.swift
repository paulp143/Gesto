import Foundation
import GestoCore
import UserNotifications

/// The notification calls the Wrapped coordinator needs. `UserNotificationCenterAdapter` implements it with the
/// system center; tests use a fake.
@MainActor
protocol WrappedNotificationCenter: AnyObject {
    func authorization() async -> NotificationAuthorization
    /// `true` if the user allowed notifications.
    func requestAuthorization() async -> Bool
    /// Posts one notification. Throws if the system refuses it; the coordinator then does not mark the year.
    func post(identifier: String, title: String, body: String) async throws
}

/// The system notification center behind `WrappedNotificationCenter`. A thin wrapper, excluded from coverage;
/// the coordinator's logic is tested through the protocol.
@MainActor
final class UserNotificationCenterAdapter: NSObject, WrappedNotificationCenter, UNUserNotificationCenterDelegate {
    /// Called on the main actor with the identifier of a notification the user clicked.
    var onOpen: (@MainActor (String) -> Void)?

    func authorization() async -> NotificationAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .authorized
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(identifier: String, title: String, body: String) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }

    // The delegate methods are called on the main thread but not isolated by the protocol. They only read
    // the identifier and hop to the main actor.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        Task { @MainActor [weak self] in
            self?.onOpen?(identifier)
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner])
    }
}
