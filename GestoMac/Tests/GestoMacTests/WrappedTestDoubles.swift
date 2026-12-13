import GestoCore

/// A Wrapped window that records what it was shown and lets a test close it like a user would.
@MainActor
final class RecordingWrappedWindow: WrappedWindowHandle {
    var onClose: (@MainActor () -> Void)?
    private(set) var shownModels: [WrappedModel] = []

    func show(model: WrappedModel) {
        shownModels.append(model)
    }

    func close() {
        userClose()
    }

    /// The closing a user causes. The callback stays set, so a second call simulates a late close report.
    func userClose() {
        onClose?()
    }
}

@MainActor
final class RecordingWrappedWindowFactory: WrappedWindowFactory {
    private(set) var made: [RecordingWrappedWindow] = []

    func makeWindow() -> any WrappedWindowHandle {
        let window = RecordingWrappedWindow()
        made.append(window)
        return window
    }
}

/// An exporter the tests hold but never call.
@MainActor
final class SilentWrappedExporter: WrappedExporting {
    func export(_ model: WrappedModel) -> Bool {
        false
    }
}

struct FakePostFailure: Error {}

/// The notification center double: the authorization is set by the test, every post is recorded.
@MainActor
final class FakeWrappedNotificationCenter: WrappedNotificationCenter {
    var status: NotificationAuthorization
    /// The answer to the permission request; the status follows it.
    var grantOnRequest: Bool
    var failsToPost: Bool
    private(set) var requestCount = 0
    private(set) var authorizationCalls = 0
    /// Optional pause inside `authorization()`, so a test can start a second refresh while the first one waits.
    var gate: (@MainActor () async -> Void)?
    private(set) var posts: [(identifier: String, title: String, body: String)] = []

    init(status: NotificationAuthorization, grantOnRequest: Bool = true, failsToPost: Bool = false) {
        self.status = status
        self.grantOnRequest = grantOnRequest
        self.failsToPost = failsToPost
    }

    func authorization() async -> NotificationAuthorization {
        authorizationCalls += 1
        if let gate {
            await gate()
        }
        return status
    }

    func requestAuthorization() async -> Bool {
        requestCount += 1
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }

    func post(identifier: String, title: String, body: String) async throws {
        if failsToPost {
            throw FakePostFailure()
        }
        posts.append((identifier, title, body))
    }
}

/// A flush timer that never fires: the flush is not under test in the Wrapped tests.
@MainActor
final class NoopUsageFlushTimer: UsageFlushTimer {
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {}

    func cancel() {}
}

/// Holds the continuation a test resumes later.
@MainActor
final class ContinuationBox {
    var continuation: CheckedContinuation<Void, Never>?
}
