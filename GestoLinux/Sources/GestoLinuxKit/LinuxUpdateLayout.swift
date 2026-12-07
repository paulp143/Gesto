/// The shape a Linux update archive must have (issue #206): one top folder `gesto-<version>` with the release
/// files below it. Judged on the listing, before anything is unpacked.
public enum LinuxUpdateLayout {
    /// `gesto-1.2.3`.
    public static func topFolderName(version: String) -> String {
        "gesto-\(version)"
    }

    /// Paths relative to the top folder that every update archive holds as regular files.
    public static let requiredFiles: [String] = [
        "bin/gesto", "bin/gesto-agent", "bin/gesto-settings", "bin/gesto-update",
        "share/gesto/version", "share/gesto/update-key.gpg", "share/gesto/update-key.fingerprint",
        "share/gesto/setup-permissions.sh", "install-user.sh",
    ]

    /// The files that must be executable after unpacking.
    public static let executables: Set<String> = ["bin/gesto", "bin/gesto-agent", "bin/gesto-settings", "bin/gesto-update"]

    public static let maximumEntries = 4096
    public static let maximumFileBytes = 268_435_456
    public static let maximumTotalBytes = 536_870_912

    /// Not empty, not absolute, only `[A-Za-z0-9._+-/]`, and no component that is empty, `.` or `..`.
    public static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/") else { return false }
        guard path.utf8.allSatisfy(isAllowedByte) else { return false }
        return path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { $0 != "" && $0 != "." && $0 != ".." }
    }

    /// `true` if the listing is within the limits, every path is safe and inside the top folder, nothing appears
    /// twice, and all `requiredFiles` are there as regular files. Extra files are allowed.
    public static func validate(_ entries: [UstarEntry], version: String) -> Bool {
        guard entries.count <= maximumEntries else { return false }
        let top = topFolderName(version: version)
        var seen = Set<String>()
        var total = 0
        var files = Set<String>()
        for entry in entries {
            guard isSafeRelativePath(entry.path), entry.path == top || entry.path.hasPrefix(top + "/"),
                  seen.insert(entry.path).inserted, entry.size <= maximumFileBytes else { return false }
            total += entry.size
            guard total <= maximumTotalBytes else { return false }
            if entry.kind == .file { files.insert(entry.path) }
        }
        return requiredFiles.allSatisfy { files.contains(top + "/" + $0) }
    }

    private static func isAllowedByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"),
             UInt8(ascii: "."), UInt8(ascii: "_"), UInt8(ascii: "+"), UInt8(ascii: "-"), UInt8(ascii: "/"):
            true
        default:
            false
        }
    }
}
