import Foundation // Data only; available on Linux via swift-corelibs-foundation.

/// Raw answer of the release endpoint (issue #133).
public struct ReleaseFeedResponse: Equatable, Sendable {
    public let statusCode: Int
    public let body: Data
    /// Value of `x-ratelimit-remaining`; nil if missing or not an integer.
    public let rateLimitRemaining: Int?
    /// True if the answer has a `Retry-After` header. GitHub sends it with its secondary rate limit, which
    /// answers 403 without `x-ratelimit-remaining` being 0.
    public let hasRetryAfter: Bool

    public init(statusCode: Int, body: Data, rateLimitRemaining: Int?, hasRetryAfter: Bool = false) {
        self.statusCode = statusCode
        self.body = body
        self.rateLimitRemaining = rateLimitRemaining
        self.hasRetryAfter = hasRetryAfter
    }
}

/// Performs the single update request (issue #133). Implementations must not retry, poll or cache.
public protocol ReleaseFeedTransport: Sendable {
    /// Throws on transport failure (offline, timeout, TLS).
    func fetchLatestRelease() async throws -> ReleaseFeedResponse
}
