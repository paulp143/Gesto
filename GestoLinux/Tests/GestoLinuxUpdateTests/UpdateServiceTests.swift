#if os(Linux)
import Foundation
import GestoAgentProtocol
import GestoCore
import Synchronization
import Testing
@testable import GestoLinuxUpdate

/// Answers 404 at once, or never (until the request is cancelled). Counts the calls and the cancellations.
private final class StubTransport: ReleaseFeedTransport, Sendable {
    private let calls = Mutex(0)
    private let cancellations = Mutex(0)
    private let hangs: Bool

    init(hangs: Bool = false) { self.hangs = hangs }

    var callCount: Int { calls.withLock { $0 } }
    var cancellationCount: Int { cancellations.withLock { $0 } }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        calls.withLock { $0 += 1 }
        if hangs {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                cancellations.withLock { $0 += 1 }
                throw error
            }
        }
        return ReleaseFeedResponse(statusCode: 404, body: Data(), rateLimitRemaining: nil)
    }
}

@MainActor
private final class Recorder {
    var statuses: [UpdateStatusMessage] = []
    var rests = 0
}

@MainActor
@Suite("UpdateService")
struct UpdateServiceTests {
    private let version = ReleaseVersion(major: 0, minor: 1, patch: 0)

    private func makeService(
        transport: StubTransport,
        blocker: UpdateInstallBlocker? = nil,
        isDebianPackage: Bool = false
    ) -> (UpdateService, Recorder) {
        let service = UpdateService(
            currentVersion: version, transport: transport, blocker: blocker,
            isDebianPackage: isDebianPackage, requestRestart: {}
        )
        let recorder = Recorder()
        service.onStatus = { recorder.statuses.append($0) }
        service.onRest = { recorder.rests += 1 }
        return (service, recorder)
    }

    private func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<500 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func settingOffMeansNoTransportCall() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.checkNow)
        service.handle(.checkAtLaunch)
        await wait { recorder.rests >= 2 }
        #expect(transport.callCount == 0)
        #expect(recorder.statuses.isEmpty)
        #expect(recorder.rests >= 2)
    }

    @Test func switchingOffCancelsARunningCheck() async {
        let transport = StubTransport(hangs: true)
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { service.status.check == .checking }
        #expect(service.status.check == .checking)
        #expect(recorder.rests == 0)
        service.handle(.setEnabled(false))
        await wait { transport.cancellationCount == 1 }
        #expect(transport.cancellationCount == 1)
        #expect(service.status.check == .idle)
        #expect(recorder.rests > 0)
    }

    @Test func inputEndCancelsAndRests() async {
        let transport = StubTransport(hangs: true)
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { service.status.check == .checking }
        service.inputEnded()
        await wait { transport.cancellationCount == 1 }
        #expect(transport.cancellationCount == 1)
        #expect(recorder.rests > 0)
    }

    @Test func restsAfterACheckFinishes() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkAtLaunch)
        await wait { recorder.rests > 0 }
        #expect(transport.callCount == 1)
        #expect(service.status.check == .noPublishedRelease)
        #expect(recorder.rests > 0)
    }

    @Test func statusFollowsEveryStateChange() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { recorder.statuses.count >= 2 }
        #expect(recorder.statuses.map(\.check) == [.checking, .noPublishedRelease])
        #expect(recorder.statuses.allSatisfy { $0.install == .idle })
    }

    @Test func aDebianInstallReportsSystemManagedAndDebian() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport, blocker: .systemManaged, isDebianPackage: true)
        #expect(service.status.blocker == .systemManaged)
        #expect(service.status.isDebianPackage)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { recorder.statuses.count >= 2 }
        #expect(recorder.statuses.allSatisfy { $0.blocker == .systemManaged && $0.isDebianPackage })
    }

    @Test func installCommandsAreIgnoredForNow() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        let before = service.status
        for command in [UpdateCommand.install, .confirm, .cancel] { service.handle(command) }
        #expect(transport.callCount == 0)
        #expect(service.status == before)
        #expect(recorder.rests == 3)
    }

    @Test func anUnknownCurrentVersionFailsTheCheck() async {
        let transport = StubTransport()
        let service = UpdateService(
            currentVersion: nil, transport: transport, blocker: nil, isDebianPackage: false, requestRestart: {}
        )
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { service.status.check == .failed(.unknownCurrentVersion) }
        #expect(service.status.check == .failed(.unknownCurrentVersion))
        #expect(transport.callCount == 0)
    }
}
#endif
