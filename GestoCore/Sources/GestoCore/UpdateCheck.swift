/// Why an update check produced no answer (issue #133).
public enum UpdateCheckFailure: Equatable, Sendable {
    case network
    case rateLimited
    case unexpectedResponse
    /// The running app's version is missing or not a valid `ReleaseVersion`.
    case unknownCurrentVersion
}

/// Result of one update check (issue #133).
public enum UpdateCheckOutcome: Equatable, Sendable {
    case updateAvailable(ReleaseInfo)
    /// Carries the running version.
    case upToDate(ReleaseVersion)
    case noPublishedRelease
    case failed(UpdateCheckFailure)
}

/// Pure evaluation of the release endpoint's answer (issue #133).
public enum UpdateCheck {
    /// 200: parse the body; a newer stable release is an update, anything else is up to date or empty.
    /// 404: no published release (also what GitHub answers while the repository is private).
    /// 429, or 403 with no requests remaining or a `Retry-After` header: rate limited. Everything else: unexpected.
    public static func outcome(for response: ReleaseFeedResponse, currentVersion: ReleaseVersion) -> UpdateCheckOutcome {
        switch response.statusCode {
        case 200:
            // `ReleaseFeed.parse` rejects bodies over `maximumResponseBytes` as invalid. The transport stops reading
            // after that many bytes, so such a body never sits in memory in full.
            switch ReleaseFeed.parse(response.body) {
            case .release(let info):
                return info.version > currentVersion ? .updateAvailable(info) : .upToDate(currentVersion)
            case .noEligibleRelease:
                return .noPublishedRelease
            case .invalid:
                return .failed(.unexpectedResponse)
            }
        case 404:
            return .noPublishedRelease
        case 429:
            return .failed(.rateLimited)
        case 403 where response.rateLimitRemaining == 0 || response.hasRetryAfter:
            return .failed(.rateLimited)
        default:
            return .failed(.unexpectedResponse)
        }
    }
}
