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

    /// A running app with a bundle identifier. The test host itself may have none, which would
    /// make `nil == nil` pass without proving anything, so Finder is used.
    private func finder() throws -> NSRunningApplication {
        try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
    }

    @Test func reportsBundleIdentifierOfActivatedApp() throws {
        let center = NotificationCenter()
        let (observer, received) = makeObserver(center: center)
        center.post(
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: try finder()]
        )
        #expect(received() == ["com.apple.finder"])
        observer.invalidate()
    }

    @Test func missingUserInfoReportsNil() {
        let center = NotificationCenter()
        let (observer, received) = makeObserver(center: center)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        #expect(received() == [nil])
        observer.invalidate()
    }

    @Test func invalidateStopsCallbacksAndIsIdempotent() throws {
        let center = NotificationCenter()
        let (observer, received) = makeObserver(center: center)
        let userInfo: [AnyHashable: Any] = [NSWorkspace.applicationUserInfoKey: try finder()]
        // One delivery first, so the empty result below proves `invalidate` and not a dead observer.
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: userInfo)
        #expect(received() == ["com.apple.finder"])
        observer.invalidate()
        observer.invalidate()
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: userInfo)
        #expect(received() == ["com.apple.finder"])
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
