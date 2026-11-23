import Foundation // Data, JSONDecoder, JSONSerialization, URL; available on Linux via swift-corelibs-foundation.

/// Newest stable release found in a GitHub response (issue #132).
public struct ReleaseInfo: Equatable, Sendable {
    public let version: ReleaseVersion
    /// Release page of exactly this repository, built from the validated version. The `html_url` of the
    /// response is never used, so a forged response cannot point the user to another page.
    public let pageURL: URL

    public init(version: ReleaseVersion, pageURL: URL) {
        self.version = version
        self.pageURL = pageURL
    }
}

/// Result of reading a GitHub release response (issue #132).
public enum ReleaseFeedParseResult: Equatable, Sendable {
    /// Newest eligible release.
    case release(ReleaseInfo)
    /// Valid JSON, but only drafts, prereleases or unusable entries.
    case noEligibleRelease
    /// Not JSON, or the top level is neither an object nor an array.
    case invalid
}

/// Reads GitHub's release API responses without any network access (issue #132).
public enum ReleaseFeed {
    /// Responses larger than this are rejected before decoding.
    public static let maximumResponseBytes = 1_048_576

    /// Release page for a version of this repository (`https://github.com/paulp143/Gesto/releases/tag/vX.Y.Z`).
    /// Release tags always carry the `v` prefix: `scripts/release/version.sh` accepts nothing else.
    /// `nil` only if the URL cannot be built, which cannot happen for a parsed version.
    public static func pageURL(for version: ReleaseVersion) -> URL? {
        URL(string: "https://github.com/paulp143/Gesto/releases/tag/v\(version)")
    }

    /// Accepts one release object (`/releases/latest`) or an array (`/releases`). Never throws.
    /// Per entry: `tag_name` must parse as `ReleaseVersion`; `draft` or `prerelease` set to true, or of the
    /// wrong type, drops the entry. Unknown fields, including `html_url`, are ignored. The newest version
    /// wins; on a tie the first entry wins. The page URL is built from the version, see `pageURL(for:)`.
    public static func parse(_ data: Data) -> ReleaseFeedParseResult {
        guard data.count <= maximumResponseBytes else { return .invalid }
        guard let top = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return .invalid
        }
        let entries: [LossyRelease]
        if top is [Any] {
            guard let decoded = try? JSONDecoder().decode([LossyRelease].self, from: data) else { return .invalid }
            entries = decoded
        } else if top is [String: Any] {
            guard let decoded = try? JSONDecoder().decode(LossyRelease.self, from: data) else { return .invalid }
            entries = [decoded]
        } else {
            return .invalid
        }
        let candidates = entries.compactMap(\.info)
        guard let first = candidates.first else { return .noEligibleRelease }
        let newest = candidates.dropFirst().reduce(first) { best, next in
            next.version > best.version ? next : best
        }
        return .release(newest)
    }
}

/// One entry of a release response. Decoding never throws: an unusable entry has `info == nil`.
private struct LossyRelease: Decodable {
    let info: ReleaseInfo?

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case draft
        case prerelease
    }

    init(from decoder: any Decoder) throws {
        guard let container = try? decoder.container(keyedBy: CodingKeys.self),
              Self.isFlagFalse(container, .draft),
              Self.isFlagFalse(container, .prerelease),
              let tag = try? container.decodeIfPresent(String.self, forKey: .tagName),
              let version = ReleaseVersion(tag),
              let url = ReleaseFeed.pageURL(for: version)
        else {
            info = nil
            return
        }
        info = ReleaseInfo(version: version, pageURL: url)
    }

    /// `true` if the key is missing, `null` or `false`; `false` if it is `true` or not a boolean.
    private static func isFlagFalse(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Bool {
        guard container.contains(key) else { return true }
        if (try? container.decodeNil(forKey: key)) == true { return true }
        guard let value = try? container.decode(Bool.self, forKey: key) else { return false }
        return !value
    }
}
