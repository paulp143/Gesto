import Foundation
import GestoCore

/// Answers immediately and counts how often it was asked. Tests never touch the network.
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

/// Collects the URLs a model asked to open.
@MainActor
final class OpenedURLs {
    private(set) var urls: [URL] = []

    func record(_ url: URL) {
        urls.append(url)
    }
}

/// A 200 answer whose newest release is `tag`.
func releaseResponse(tag: String) -> ReleaseFeedResponse {
    let json = #"{"tag_name":"\#(tag)","html_url":"https://github.com/paulp143/Gesto/releases/tag/\#(tag)"}"#
    return ReleaseFeedResponse(statusCode: 200, body: Data(json.utf8), rateLimitRemaining: nil)
}
