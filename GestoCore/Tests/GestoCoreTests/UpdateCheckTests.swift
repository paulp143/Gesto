import Foundation
import Testing
@testable import GestoCore

@Suite("UpdateCheck")
struct UpdateCheckTests {
    private let current = ReleaseVersion(major: 0, minor: 2, patch: 0)!

    private func releaseJSON(tag: String) -> Data {
        Data(#"{"tag_name":"\#(tag)","html_url":"https://github.com/paulp143/Gesto/releases/tag/\#(tag)"}"#.utf8)
    }

    private func response(_ status: Int, body: Data = Data(), remaining: Int? = nil) -> ReleaseFeedResponse {
        ReleaseFeedResponse(statusCode: status, body: body, rateLimitRemaining: remaining)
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

    @Test func redirectIsUnexpected() {
        #expect(outcome(response(301)) == .failed(.unexpectedResponse))
        #expect(outcome(response(304)) == .failed(.unexpectedResponse))
    }

    @Test func serverErrorIsUnexpected() {
        #expect(outcome(response(500)) == .failed(.unexpectedResponse))
    }
}
