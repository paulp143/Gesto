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

/// Waits inside `fetchLatestRelease` until the test calls `resume`.
actor SuspendingReleaseFeedTransport: ReleaseFeedTransport {
    private(set) var fetchCount = 0
    private var continuation: CheckedContinuation<ReleaseFeedResponse, any Error>?

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        fetchCount += 1
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }

    func resume(with response: ReleaseFeedResponse) {
        continuation?.resume(returning: response)
        continuation = nil
    }
}

private struct TestFailure: Error {}

private func newerRelease() -> ReleaseFeedResponse {
    let json = #"{"tag_name":"v0.3.0","html_url":"https://github.com/paulp143/Gesto/releases/tag/v0.3.0"}"#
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

    private func waitForFetch(_ transport: SuspendingReleaseFeedTransport) async {
        for _ in 0..<1000 {
            if await transport.fetchCount > 0 { return }
            await Task.yield()
        }
        Issue.record("the transport was never asked")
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
        let url = try #require(URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0"))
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
        await transport.resume(with: newerRelease())
        await first.value
        #expect(controller.state.availableUpdate != nil)
    }

    @Test("switching off during a check drops the result")
    func switchingOffMidFlightDropsResult() async {
        let transport = SuspendingReleaseFeedTransport()
        let enabled = Flag(true)
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { enabled.value })
        let check = Task { await controller.checkNow() }
        await waitForFetch(transport)
        enabled.value = false
        controller.settingDidChange(isEnabled: false)
        await transport.resume(with: newerRelease())
        await check.value
        #expect(controller.state == .idle)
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

    @Test("switching the setting on does not check")
    func settingOnDoesNotCheck() async {
        let transport = FakeReleaseFeedTransport(result: .success(newerRelease()))
        let controller = UpdateCheckController(currentVersion: current, transport: transport, isEnabled: { true })
        controller.settingDidChange(isEnabled: true)
        #expect(await transport.fetchCount == 0)
        #expect(controller.state == .idle)
    }

    @Test("availableUpdate is set only for an available update")
    func availableUpdateOnlyForUpdate() throws {
        let version = try #require(ReleaseVersion("0.3.0"))
        let url = try #require(URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0"))
        let info = ReleaseInfo(version: version, pageURL: url)
        #expect(UpdateCheckState.finished(.updateAvailable(info)).availableUpdate == info)
        #expect(UpdateCheckState.idle.availableUpdate == nil)
        #expect(UpdateCheckState.checking.availableUpdate == nil)
        #expect(UpdateCheckState.finished(.upToDate(version)).availableUpdate == nil)
        #expect(UpdateCheckState.finished(.failed(.network)).availableUpdate == nil)
    }
}
