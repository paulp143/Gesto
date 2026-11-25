import Foundation
import Testing
@testable import GestoCore

/// Answers immediately and counts how often it was asked.
actor FakeReleaseFeedTransport: ReleaseFeedTransport {
    private(set) var fetchCount = 0
    private let result: Result<ReleaseFeedResponse, any Error>

    init(result: Result<ReleaseFeedResponse, any Error>) {
        self.result = result
    }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        fetchCount += 1
        return try result.get()
    }
}

/// Waits inside `fetchLatestRelease` until the test resumes a request. Requests are numbered from 1 in
/// the order they arrive. Cancelling a request records it and ends it with `CancellationError`, like
/// URLSession does. With `ignoresCancellation` the request keeps waiting after a cancel and can still
/// deliver a result later, like a transport that does not honor cancellation.
actor SuspendingReleaseFeedTransport: ReleaseFeedTransport {
    private(set) var fetchCount = 0
    /// Cancellations that ended a request.
    private(set) var cancelCount = 0
    /// Cancellation signals received, whether or not the request honored them.
    private(set) var cancelSignals = 0
    private let ignoresCancellation: Bool
    private var continuations: [Int: CheckedContinuation<ReleaseFeedResponse, any Error>] = [:]

    init(ignoresCancellation: Bool = false) {
        self.ignoresCancellation = ignoresCancellation
    }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        fetchCount += 1
        let id = fetchCount
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuations[id] = $0 }
        } onCancel: {
            Task { await self.cancel(request: id) }
        }
    }

    private func cancel(request id: Int) {
        cancelSignals += 1
        guard !ignoresCancellation, let continuation = continuations.removeValue(forKey: id) else { return }
        cancelCount += 1
        continuation.resume(throwing: CancellationError())
    }

    /// Answers request `id`. Does nothing if it was already cancelled or answered.
    func resume(request id: Int, with response: ReleaseFeedResponse) {
        continuations.removeValue(forKey: id)?.resume(returning: response)
    }

    /// Fails request `id`. Does nothing if it was already cancelled or answered.
    func resume(request id: Int, throwing error: any Error) {
        continuations.removeValue(forKey: id)?.resume(throwing: error)
    }
}

private struct TestFailure: Error {}

private func newerRelease(tag: String = "v0.3.0") -> ReleaseFeedResponse {
    let json = #"{"tag_name":"\#(tag)"}"#
    return ReleaseFeedResponse(statusCode: 200, body: Data(json.utf8), rateLimitRemaining: nil)
}

/// Collects the states the controller reports.
@MainActor
private final class StateLog {
    var states: [UpdateCheckState] = []
}

@MainActor
private final class Flag {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}

@Suite("UpdateCheckController")
@MainActor
struct UpdateCheckControllerTests {
    private let current = ReleaseVersion(major: 0, minor: 2, patch: 0)

    /// Waits until the transport has been asked `count` times.
    private func waitForFetch(_ transport: SuspendingReleaseFeedTransport, count: Int = 1) async {
        for _ in 0..<1000 {
            if await transport.fetchCount >= count { return }
            await Task.yield()
        }
        Issue.record("the transport was asked fewer than \(count) times")
    }

    /// Waits until the transport has received `count` cancellation signals.
    private func waitForCancel(_ transport: SuspendingReleaseFeedTransport, count: Int = 1) async {
        for _ in 0..<1000 {
            if await transport.cancelSignals >= count { return }
            await Task.yield()
        }
        Issue.record("the transport saw fewer than \(count) cancellations")
    }

    @Test("with the setting off the transport is never called")
    func disabledNeverFetches() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { false })
        await controller.checkAtLaunch()
        await controller.checkNow()
        #expect(await transport.fetchCount == 0)
        #expect(controller.state == .idle)
    }

    @Test("with the setting on one check fetches once and reports the update")
    func enabledFetchesOnce() async throws {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let log = StateLog()
        controller.onStateChange = { log.states.append($0) }
        await controller.checkNow()
        #expect(await transport.fetchCount == 1)
        let version = try #require(ReleaseVersion("0.3.0"))
        let url = try #require(ReleaseFeed.pageURL(for: version))
        let expected = UpdateCheckState.finished(.updateAvailable(ReleaseInfo(version: version, pageURL: url)))
        #expect(log.states == [.checking, expected])
        #expect(controller.state.availableUpdate?.version == version)
    }

    @Test("a thrown error is a network failure")
    func thrownErrorIsNetworkFailure() async {
        let transport = FakeReleaseFeedTransport(result: .failure(TestFailure()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        await controller.checkNow()
        #expect(controller.state == .finished(.failed(.network)))
    }

    @Test("an unknown running version does not fetch")
    func unknownVersionDoesNotFetch() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: nil, transport: transport, isEnabled: { true })
        await controller.checkAtLaunch()
        #expect(await transport.fetchCount == 0)
        #expect(controller.state == .finished(.failed(.unknownCurrentVersion)))
    }

    @Test("a second check while checking is ignored")
    func secondCheckWhileCheckingIsIgnored() async {
        let transport = SuspendingReleaseFeedTransport()
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let first = Task { await controller.checkNow() }
        await waitForFetch(transport)
        await controller.checkNow()
        #expect(await transport.fetchCount == 1)
        await transport.resume(request: 1, with: newerRelease())
        await first.value
        #expect(controller.state.availableUpdate != nil)
    }

    @Test("the launch check while a check is running does not fetch again")
    func launchCheckWhileCheckingIsIgnored() async {
        let transport = SuspendingReleaseFeedTransport()
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let running = Task { await controller.checkNow() }
        await waitForFetch(transport)
        await controller.checkAtLaunch()
        #expect(await transport.fetchCount == 1)
        await transport.resume(request: 1, with: newerRelease())
        await running.value
    }

    @Test("the launch check runs once per launch, the button checks again")
    func launchCheckRunsOnce() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        await controller.checkAtLaunch()
        await controller.checkAtLaunch()
        #expect(await transport.fetchCount == 1)
        await controller.checkNow()
        #expect(await transport.fetchCount == 2)
    }

    @Test("switching off during a check cancels the request and drops the result")
    func switchingOffMidFlightCancelsRequest() async {
        let transport = SuspendingReleaseFeedTransport()
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let check = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        controller.settingDidChange(isEnabled: false)
        await waitForCancel(transport)
        await transport.resume(request: 1, with: newerRelease())
        await check.value
        #expect(controller.state == .idle)
        #expect(await transport.cancelCount == 1)
    }

    @Test("off and on again during a check: only the newer request counts")
    func offThenOnDuringFlightIgnoresStaleResult() async {
        let transport = SuspendingReleaseFeedTransport()
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let first = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        controller.settingDidChange(isEnabled: false)
        enabled.value = true
        controller.settingDidChange(isEnabled: true)
        let second = Task { await controller.checkNow() }
        await waitForFetch(transport, count: 2)
        await waitForCancel(transport)
        await transport.resume(request: 1, with: newerRelease(tag: "v0.3.0"))
        await transport.resume(request: 2, with: newerRelease(tag: "v0.4.0"))
        await first.value
        await second.value
        #expect(controller.state.availableUpdate?.version == ReleaseVersion(major: 0, minor: 4, patch: 0))
        #expect(await transport.fetchCount == 2)
        #expect(await transport.cancelCount == 1)
    }

    @Test("a cancelled run that ends while the newer request is pending leaves the state alone")
    func supersededRunDoesNotTouchTheState() async {
        let transport = SuspendingReleaseFeedTransport()
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let log = StateLog()
        controller.onStateChange = { log.states.append($0) }
        let first = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        controller.settingDidChange(isEnabled: false)
        enabled.value = true
        controller.settingDidChange(isEnabled: true)
        let second = Task { await controller.checkNow() }
        await waitForFetch(transport, count: 2)
        await waitForCancel(transport)
        await first.value
        // The first run has ended; the second request is still pending.
        #expect(controller.state == .checking)
        await transport.resume(request: 2, with: newerRelease(tag: "v0.4.0"))
        await second.value
        #expect(controller.state.availableUpdate?.version == ReleaseVersion(major: 0, minor: 4, patch: 0))
        #expect(!log.states.contains { if case .finished(.failed) = $0 { return true } else { return false } })
    }

    @Test("a stale success from a transport that ignores cancellation does not replace the state")
    func staleSuccessDoesNotReplaceTheState() async {
        let transport = SuspendingReleaseFeedTransport(ignoresCancellation: true)
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let first = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        controller.settingDidChange(isEnabled: false)
        enabled.value = true
        controller.settingDidChange(isEnabled: true)
        let second = Task { await controller.checkNow() }
        await waitForFetch(transport, count: 2)
        await transport.resume(request: 1, with: newerRelease(tag: "v0.3.0"))
        await first.value
        #expect(controller.state == .checking)
        await transport.resume(request: 2, with: newerRelease(tag: "v0.4.0"))
        await second.value
        #expect(controller.state.availableUpdate?.version == ReleaseVersion(major: 0, minor: 4, patch: 0))
    }

    @Test("a stale result after off and on again is dropped even without a new check")
    func staleResultAfterOffThenOnIsDropped() async {
        let transport = SuspendingReleaseFeedTransport(ignoresCancellation: true)
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let first = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        controller.settingDidChange(isEnabled: false)
        enabled.value = true
        controller.settingDidChange(isEnabled: true)
        await transport.resume(request: 1, with: newerRelease())
        await first.value
        #expect(controller.state == .idle)
        #expect(controller.state.availableUpdate == nil)
    }

    @Test("a caller that is already cancelled starts no request")
    func cancelledCallerStartsNoRequest() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let check = Task { await controller.checkNow() }
        check.cancel()
        await check.value
        #expect(await transport.fetchCount == 0)
        #expect(controller.state == .idle)
    }

    @Test("a state callback that switches the setting off prevents the request")
    func reentrantSwitchOffPreventsTheRequest() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        controller.onStateChange = { [unowned controller] state in
            if state == .checking {
                enabled.value = false
                controller.settingDidChange(isEnabled: false)
            }
        }
        await controller.checkNow()
        #expect(await transport.fetchCount == 0)
        #expect(controller.state == .idle)
    }

    @Test("the launch check is used up even if the setting was off at launch")
    func launchCheckIsConsumedWhenOff() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let enabled = Flag(false)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        await controller.checkAtLaunch()
        enabled.value = true
        controller.settingDidChange(isEnabled: true)
        await controller.checkAtLaunch()
        #expect(await transport.fetchCount == 0)
        await controller.checkNow()
        #expect(await transport.fetchCount == 1)
    }

    @Test("an error that arrives while the setting is off leaves no stale failure")
    func errorWhileDisabledStaysIdle() async {
        let transport = SuspendingReleaseFeedTransport()
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let check = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        await transport.resume(request: 1, throwing: TestFailure())
        await check.value
        #expect(controller.state == .idle)
    }

    @Test("cancelling the caller cancels the request and returns to idle")
    func cancellingTheCallerReturnsToIdle() async {
        let transport = SuspendingReleaseFeedTransport()
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let check = Task { await controller.checkNow() }
        await waitForFetch(transport)
        check.cancel()
        await check.value
        #expect(controller.state == .idle)
        #expect(await transport.cancelCount == 1)
    }

    @Test("a new result replaces an earlier update hint")
    func newResultReplacesEarlierHint() async {
        let transport = SuspendingReleaseFeedTransport()
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let first = Task { await controller.checkNow() }
        await waitForFetch(transport)
        await transport.resume(request: 1, with: newerRelease())
        await first.value
        #expect(controller.state.availableUpdate != nil)

        let second = Task { await controller.checkNow() }
        await waitForFetch(transport, count: 2)
        #expect(controller.state == .checking)
        await transport.resume(request: 2, with: ReleaseFeedResponse(statusCode: 404, body: Data(), rateLimitRemaining: nil))
        await second.value
        #expect(controller.state == .finished(.noPublishedRelease))
        #expect(controller.state.availableUpdate == nil)
    }

    @Test("switching the setting off clears a finished state")
    func settingOffClearsFinishedState() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        await controller.checkNow()
        #expect(controller.state.availableUpdate != nil)
        controller.settingDidChange(isEnabled: false)
        #expect(controller.state == .idle)
        #expect(controller.state.availableUpdate == nil)
    }

    @Test("a failed check is followed by a successful one that ends up to date")
    func recoversAfterFailure() async {
        let failing = FakeReleaseFeedTransport(result: .failure(TestFailure()))
        let log = StateLog()
        let controller = UpdateCheckController(currentVersion: current, transport: failing, isEnabled: { true })
        controller.onStateChange = { log.states.append($0) }
        await controller.checkNow()
        #expect(controller.state == .finished(.failed(.network)))

        let upToDate = ReleaseFeedResponse(
            statusCode: 200, body: Data(#"{"tag_name":"v0.2.0"}"#.utf8), rateLimitRemaining: nil
        )
        let working = FakeReleaseFeedTransport(result: .success(upToDate))
        let second = UpdateCheckController(currentVersion: current, transport: working, isEnabled: { true })
        await second.checkNow()
        #expect(second.state == .finished(.upToDate(ReleaseVersion(major: 0, minor: 2, patch: 0)!)))
    }

    @Test("switching the setting off clears every kind of finished state", arguments: [
        ReleaseFeedResponse(statusCode: 404, body: Data(), rateLimitRemaining: nil),
        ReleaseFeedResponse(statusCode: 429, body: Data(), rateLimitRemaining: nil),
        ReleaseFeedResponse(statusCode: 200, body: Data(#"{"tag_name":"v0.2.0"}"#.utf8), rateLimitRemaining: nil),
    ])
    func switchingOffClearsFailedAndEmptyStates(_ response: ReleaseFeedResponse) async {
        let transport = FakeReleaseFeedTransport(result: .success(response))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        await controller.checkNow()
        #expect(controller.state != .idle)
        controller.settingDidChange(isEnabled: false)
        #expect(controller.state == .idle)
    }

    @Test("switching the setting on does not check")
    func settingOnDoesNotCheck() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        controller.settingDidChange(isEnabled: true)
        #expect(await transport.fetchCount == 0)
        #expect(controller.state == .idle)
    }

    @Test("observers see each state change only once")
    func stateCallbackFiresOnlyForRealChanges() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let log = StateLog()
        controller.onStateChange = { log.states.append($0) }
        controller.settingDidChange(isEnabled: false)
        #expect(log.states.isEmpty)
        await controller.checkNow()
        controller.settingDidChange(isEnabled: false)
        controller.settingDidChange(isEnabled: false)
        #expect(log.states.count == 3)
        #expect(log.states.last == .idle)
    }

    @Test("availableUpdate is set only for an available update")
    func availableUpdateOnlyForUpdate() throws {
        let version = try #require(ReleaseVersion("0.3.0"))
        let url = try #require(ReleaseFeed.pageURL(for: version))
        let info = ReleaseInfo(version: version, pageURL: url)
        #expect(UpdateCheckState.finished(.updateAvailable(info)).availableUpdate == info)
        #expect(UpdateCheckState.idle.availableUpdate == nil)
        #expect(UpdateCheckState.checking.availableUpdate == nil)
        #expect(UpdateCheckState.finished(.upToDate(version)).availableUpdate == nil)
        #expect(UpdateCheckState.finished(.failed(.network)).availableUpdate == nil)
    }

    @Test("a used-up launch check stays used up after the setting is switched off and on again")
    func launchCheckStaysUsedUpAfterOffAndOn() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        await controller.checkAtLaunch()
        #expect(await transport.fetchCount == 1)
        controller.settingDidChange(isEnabled: false)
        controller.settingDidChange(isEnabled: true)
        await controller.checkAtLaunch()
        #expect(await transport.fetchCount == 1)
        await controller.checkNow()
        #expect(await transport.fetchCount == 2)
    }

    @Test("a result that arrives while the setting is off is dropped even without a settings callback")
    func successWhileDisabledStaysIdle() async {
        let transport = SuspendingReleaseFeedTransport()
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let check = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        await transport.resume(request: 1, with: newerRelease())
        await check.value
        #expect(controller.state == .idle)
        #expect(controller.state.availableUpdate == nil)
    }

    @Test("a cancellation error from the transport, with nobody cancelling, is a network failure")
    func transportCancellationErrorIsANetworkFailure() async {
        let transport = FakeReleaseFeedTransport(result: .failure(CancellationError()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        await controller.checkNow()
        #expect(controller.state == .finished(.failed(.network)))
    }

    @Test("a repeated check hides the earlier update hint while it runs")
    func repeatedCheckHidesTheHintWhileChecking() async throws {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        let log = StateLog()
        controller.onStateChange = { log.states.append($0) }
        await controller.checkNow()
        let first = try #require(controller.state.availableUpdate)
        await controller.checkNow()
        #expect(log.states == [
            .checking, .finished(.updateAvailable(first)),
            .checking, .finished(.updateAvailable(first)),
        ])
        #expect(log.states.filter { $0 == .checking }.allSatisfy { $0.availableUpdate == nil })
    }

    @Test("a repeated check with an unknown running version reports the failure once")
    func unknownVersionIsReportedOnce() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: nil, transport: transport, isEnabled: { true })
        let log = StateLog()
        controller.onStateChange = { log.states.append($0) }
        await controller.checkNow()
        await controller.checkNow()
        #expect(log.states == [.finished(.failed(.unknownCurrentVersion))])
        #expect(await transport.fetchCount == 0)
    }
}
