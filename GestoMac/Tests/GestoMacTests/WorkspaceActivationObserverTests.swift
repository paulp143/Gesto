import AppKit
import Testing

@MainActor
@Suite("WorkspaceActivationObserver")
struct WorkspaceActivationObserverTests {
    /// Records the identifiers the observer reports. Delivery is synchronous (`queue: nil`) so the tests need no run loop.
    private func makeObserver(center: NotificationCenter) -> (WorkspaceActivationObserver, () -> [String?]) {
        var received: [String?] = []
        let observer = WorkspaceActivationObserver(center: center, queue: nil) { received.append($0) }
        return (observer, { received })
    }

    @Test func reportsBundleIdentifierOfActivatedApp() {
        let center = NotificationCenter()
        let (observer, received) = makeObserver(center: center)
        center.post(
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current]
        )
        #expect(received() == [NSRunningApplication.current.bundleIdentifier])
        observer.invalidate()
    }

    @Test func missingUserInfoReportsNil() {
        let center = NotificationCenter()
        let (observer, received) = makeObserver(center: center)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        #expect(received() == [nil])
        observer.invalidate()
    }

    @Test func invalidateStopsCallbacksAndIsIdempotent() {
        let center = NotificationCenter()
        let (observer, received) = makeObserver(center: center)
        observer.invalidate()
        observer.invalidate()
        center.post(
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current]
        )
        #expect(received().isEmpty)
    }

    @Test func wrongUserInfoTypeReportsNil() {
        let notification = Notification(
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: "not an app"]
        )
        #expect(WorkspaceActivationObserver.bundleIdentifier(from: notification) == nil)
    }
}
