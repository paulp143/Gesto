import Foundation
import Testing
@testable import GestoCore

@Suite("UpdateCheck")
struct UpdateCheckTests {
    private let current = ReleaseVersion(major: 0, minor: 2, patch: 0)!

    private func releaseJSON(tag: String) -> Data {
        Data(#"{"tag_name":"\#(tag)","html_url":"https://github.com/paulp143/Gesto/releases/tag/\#(tag)"}"#.utf8)
    }

    private func response(
        _ status: Int,
        body: Data = Data(),
        remaining: Int? = nil,
        retryAfter: Bool = false
    ) -> ReleaseFeedResponse {
        ReleaseFeedResponse(statusCode: status, body: body, rateLimitRemaining: remaining, hasRetryAfter: retryAfter)
    }

    private func outcome(_ response: ReleaseFeedResponse) -> UpdateCheckOutcome {
        UpdateCheck.outcome(for: response, currentVersion: current)
    }

    @Test func newerReleaseIsAvailable() throws {
        let result = outcome(response(200, body: releaseJSON(tag: "v0.3.0")))
        let version = try #require(ReleaseVersion("0.3.0"))
        let url = try #require(URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0"))
        #expect(result == .updateAvailable(ReleaseInfo(version: version, pageURL: url)))
    }

    @Test func sameReleaseIsUpToDate() {
        #expect(outcome(response(200, body: releaseJSON(tag: "v0.2.0"))) == .upToDate(current))
    }

    @Test func olderReleaseIsUpToDate() {
        #expect(outcome(response(200, body: releaseJSON(tag: "v0.1.0"))) == .upToDate(current))
    }

    @Test func emptyListMeansNoPublishedRelease() {
        #expect(outcome(response(200, body: Data("[]".utf8))) == .noPublishedRelease)
    }

    @Test func brokenBodyIsUnexpected() {
        #expect(outcome(response(200, body: Data("{".utf8))) == .failed(.unexpectedResponse))
    }

    @Test func oversizedBodyIsUnexpected() {
        let body = Data(repeating: 0x20, count: ReleaseFeed.maximumResponseBytes + 1)
        #expect(outcome(response(200, body: body)) == .failed(.unexpectedResponse))
    }

    @Test func notFoundMeansNoPublishedRelease() {
        #expect(outcome(response(404)) == .noPublishedRelease)
    }

    @Test func tooManyRequestsIsRateLimited() {
        #expect(outcome(response(429)) == .failed(.rateLimited))
    }

    @Test func forbiddenWithNoRemainingIsRateLimited() {
        #expect(outcome(response(403, remaining: 0)) == .failed(.rateLimited))
    }

    @Test func forbiddenWithRemainingIsUnexpected() {
        #expect(outcome(response(403, remaining: 5)) == .failed(.unexpectedResponse))
        #expect(outcome(response(403, remaining: nil)) == .failed(.unexpectedResponse))
    }

    @Test("a 403 with Retry-After is the secondary rate limit, whatever x-ratelimit-remaining says")
    func forbiddenWithRetryAfterIsRateLimited() {
        #expect(outcome(response(403, remaining: nil, retryAfter: true)) == .failed(.rateLimited))
        #expect(outcome(response(403, remaining: 5, retryAfter: true)) == .failed(.rateLimited))
    }

    @Test("Retry-After on another status does not make it a rate limit")
    func retryAfterOnOtherStatusIsIgnored() {
        #expect(outcome(response(503, retryAfter: true)) == .failed(.unexpectedResponse))
    }

    @Test("the last allowed request (remaining 0) still delivers its answer")
    func successWithNoRemainingStillCounts() {
        #expect(outcome(response(200, body: releaseJSON(tag: "v0.3.0"), remaining: 0)).isUpdateAvailable)
    }

    @Test func otherServerErrorsAreUnexpected() {
        for status in [401, 410, 451, 502, 503] {
            #expect(outcome(response(status)) == .failed(.unexpectedResponse))
        }
    }

    @Test func redirectIsUnexpected() {
        #expect(outcome(response(301)) == .failed(.unexpectedResponse))
        #expect(outcome(response(304)) == .failed(.unexpectedResponse))
    }

    @Test func serverErrorIsUnexpected() {
        #expect(outcome(response(500)) == .failed(.unexpectedResponse))
    }
}

private extension UpdateCheckOutcome {
    var isUpdateAvailable: Bool {
        if case .updateAvailable = self { return true }
        return false
    }
}
