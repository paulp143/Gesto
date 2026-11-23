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

    /// Responses nested deeper than this are rejected before decoding. GitHub's release objects nest a few
    /// levels; the JSON parsers recurse per level and overflow the stack on hostile input within 1 MiB.
    public static let maximumNestingDepth = 64

    /// "owner/name" of the GitHub repository. The one place the release page URL and the API endpoint of the
    /// transport are derived from, so a rename cannot leave them out of sync.
    public static let repositorySlug = "paulp143/Gesto"

    /// Release page for a version of this repository (`https://github.com/paulp143/Gesto/releases/tag/vX.Y.Z`).
    /// Release tags always carry the `v` prefix: `scripts/release/version.sh` accepts nothing else.
    /// `nil` only if the URL cannot be built, which cannot happen for a parsed version.
    public static func pageURL(for version: ReleaseVersion) -> URL? {
        URL(string: "https://github.com/\(repositorySlug)/releases/tag/v\(version)")
    }

    /// Accepts one release object (`/releases/latest`) or an array (`/releases`). Never throws.
    /// Per entry: `tag_name` must parse as `ReleaseVersion`; `draft` or `prerelease` set to true, or of the
    /// wrong type, drops the entry. Unknown fields, including `html_url`, are ignored. The newest version
    /// wins; on a tie the first entry wins. The page URL is built from the version, see `pageURL(for:)`.
    public static func parse(_ data: Data) -> ReleaseFeedParseResult {
        guard data.count <= maximumResponseBytes, nestingDepth(of: data) <= maximumNestingDepth else { return .invalid }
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

extension ReleaseFeed {
    /// Deepest nesting of `[` and `{` outside strings, found in one linear pass without recursion. Does not
    /// validate the JSON; it only has to be an upper bound for what the parsers will recurse into.
    static func nestingDepth(of data: Data) -> Int {
        var depth = 0
        var deepest = 0
        var inString = false
        var escaped = false
        for byte in data {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""):
                inString = true
            case UInt8(ascii: "["), UInt8(ascii: "{"):
                depth += 1
                deepest = max(deepest, depth)
                if deepest > maximumNestingDepth { return deepest }
            case UInt8(ascii: "]"), UInt8(ascii: "}"):
                depth = max(0, depth - 1)
            default:
                break
            }
        }
        return deepest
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
