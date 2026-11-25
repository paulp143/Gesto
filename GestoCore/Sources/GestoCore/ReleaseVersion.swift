/// Version of a Gesto release, "MAJOR.MINOR.PATCH" with an optional lowercase "v" prefix (issue #132).
/// Same format as scripts/release/version.sh: no leading zeros, no suffixes.
public struct ReleaseVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    /// Returns nil if any component is negative.
    public init?(major: Int, minor: Int, patch: Int) {
        guard major >= 0, minor >= 0, patch >= 0 else { return nil }
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    /// Parses "1.2.3" or "v1.2.3". Returns nil for anything else; never traps.
    public init?(_ string: String) {
        var body = Substring(string)
        if body.first == "v" {
            body = body.dropFirst()
        }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var values: [Int] = []
        for part in parts {
            guard !part.isEmpty,
                  part.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }),
                  part == "0" || part.first != "0",
                  let value = Int(part)
            else { return nil }
            values.append(value)
        }
        self.init(major: values[0], minor: values[1], patch: values[2])
    }

    /// "1.2.3" without "v".
    public var description: String { "\(major).\(minor).\(patch)" }

    public static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}
