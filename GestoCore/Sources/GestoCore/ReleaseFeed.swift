import Foundation // Data, JSONDecoder, JSONSerialization, URL; available on Linux via swift-corelibs-foundation.

/// One downloadable asset of a release (issue #192). Only the values the installer needs: the download
/// URL is never taken from the response, it is built from the id.
public struct ReleaseAsset: Equatable, Sendable {
    /// GitHub asset id, greater than 0.
    public let id: Int
    /// Announced size in bytes, 1 to the cap of its kind (`ReleaseFeed.maximumInstallArchiveBytes`,
    /// `maximumLinuxArchiveBytes` or `maximumSignatureBytes`).
    public let size: Int

    public init(id: Int, size: Int) {
        self.id = id
        self.size = size
    }
}

/// Newest stable release found in a GitHub response (issue #132).
public struct ReleaseInfo: Equatable, Sendable {
    public let version: ReleaseVersion
    /// Release page of exactly this repository, built from the validated version. The `html_url` of the
    /// response is never used, so a forged response cannot point the user to another page.
    public let pageURL: URL
    /// `Gesto-<version>.zip` of this release (issue #192); nil if it is missing, ambiguous or unusable.
    /// Then only the release page is offered.
    public let installArchive: ReleaseAsset?
    /// `gesto-<version>-linux-amd64.tar.gz` (issue #204); nil if it is missing, ambiguous, not uploaded or larger
    /// than `ReleaseFeed.maximumLinuxArchiveBytes`.
    public let linuxArchive: ReleaseAsset?
    /// `<linux archive>.sig`, the detached signature (issue #204); nil under the same rules with
    /// `ReleaseFeed.maximumSignatureBytes`.
    public let linuxSignature: ReleaseAsset?

    public init(
        version: ReleaseVersion,
        pageURL: URL,
        installArchive: ReleaseAsset? = nil,
        linuxArchive: ReleaseAsset? = nil,
        linuxSignature: ReleaseAsset? = nil
    ) {
        self.version = version
        self.pageURL = pageURL
        self.installArchive = installArchive
        self.linuxArchive = linuxArchive
        self.linuxSignature = linuxSignature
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

    /// Hard cap for the update archive: 50 MiB. Larger announced sizes are ignored, so the installer never
    /// starts a download of that size.
    public static let maximumInstallArchiveBytes = 52_428_800

    /// "Gesto-1.2.3.zip": the only asset name the installer accepts, built from the validated version.
    public static func installArchiveName(for version: ReleaseVersion) -> String {
        "Gesto-\(version).zip"
    }

    /// Hard cap for the Linux archive: 128 MiB. The release build of the five static binaries packs to a fraction
    /// of that; a larger announced size is ignored, so the installer never starts such a download.
    public static let maximumLinuxArchiveBytes = 134_217_728

    /// Hard cap for the detached signature: 8 KiB (a binary signature of a few hundred bytes).
    public static let maximumSignatureBytes = 8_192

    /// "gesto-1.2.3-linux-amd64.tar.gz": the only Linux archive name accepted, built from the validated version.
    public static func linuxArchiveName(for version: ReleaseVersion) -> String {
        "gesto-\(version)-linux-amd64.tar.gz"
    }

    /// "gesto-1.2.3-linux-amd64.tar.gz.sig": the detached signature of the Linux archive.
    public static func linuxSignatureName(for version: ReleaseVersion) -> String {
        linuxArchiveName(for: version) + ".sig"
    }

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
        case assets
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
        // `assets` of the wrong type, or entries of the wrong type, only cost the archive, not the release.
        let assets = (try? container.decodeIfPresent([LossyAsset].self, forKey: .assets)) ?? []
        info = ReleaseInfo(
            version: version,
            pageURL: url,
            installArchive: Self.uniqueAsset(
                named: ReleaseFeed.installArchiveName(for: version), in: assets,
                maximumBytes: ReleaseFeed.maximumInstallArchiveBytes
            ),
            linuxArchive: Self.uniqueAsset(
                named: ReleaseFeed.linuxArchiveName(for: version), in: assets,
                maximumBytes: ReleaseFeed.maximumLinuxArchiveBytes
            ),
            linuxSignature: Self.uniqueAsset(
                named: ReleaseFeed.linuxSignatureName(for: version), in: assets,
                maximumBytes: ReleaseFeed.maximumSignatureBytes
            )
        )
    }

    /// The one asset called `name`, if it is usable. Zero or several assets of that name, a state other than
    /// "uploaded", an id of 0 or less, or a size outside 1...`maximumBytes` mean no asset. Every other asset is
    /// ignored. Used for the zip (`Gesto-<version>.zip`) and, since issue #204, for the Linux archive and its
    /// signature.
    private static func uniqueAsset(named name: String, in assets: [LossyAsset], maximumBytes: Int) -> ReleaseAsset? {
        let matches = assets.filter { $0.name == name }
        guard matches.count == 1, let match = matches.first,
              let id = match.id, id > 0,
              let size = match.size, size > 0, size <= maximumBytes,
              match.state == "uploaded"
        else { return nil }
        return ReleaseAsset(id: id, size: size)
    }

    /// `true` if the key is missing, `null` or `false`; `false` if it is `true` or not a boolean.
    private static func isFlagFalse(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Bool {
        guard container.contains(key) else { return true }
        if (try? container.decodeNil(forKey: key)) == true { return true }
        guard let value = try? container.decode(Bool.self, forKey: key) else { return false }
        return !value
    }
}

/// One entry of the `assets` array. Decoding never throws: a field of the wrong type is nil.
private struct LossyAsset: Decodable {
    let name: String?
    let id: Int?
    let size: Int?
    let state: String?

    private enum CodingKeys: String, CodingKey {
        case name
        case id
        case size
        case state
    }

    init(from decoder: any Decoder) throws {
        guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
            name = nil
            id = nil
            size = nil
            state = nil
            return
        }
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? nil
        id = (try? container.decodeIfPresent(Int.self, forKey: .id)) ?? nil
        size = (try? container.decodeIfPresent(Int.self, forKey: .size)) ?? nil
        state = (try? container.decodeIfPresent(String.self, forKey: .state)) ?? nil
    }
}
