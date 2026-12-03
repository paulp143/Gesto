/// Reads the `--status-fd` output of `gpgv` (issue #206). The exit status alone is not trusted: a signature
/// counts only if gpgv also reported exactly one good and one valid signature and nothing that speaks against it.
/// Pure: no imports.
public enum GpgvStatus {
    private static let prefix = "[GNUPG:] "
    private static let rejecting: Set<Substring> = [
        "BADSIG", "ERRSIG", "EXPSIG", "EXPKEYSIG", "REVKEYSIG", "NO_PUBKEY", "NODATA", "FAILURE",
    ]

    /// Valid only with exit status 0, exactly one `VALIDSIG` and one `GOODSIG` line, and none of `BADSIG`,
    /// `ERRSIG`, `EXPSIG`, `EXPKEYSIG`, `REVKEYSIG`, `NO_PUBKEY`, `NODATA`, `FAILURE`. Lines without the
    /// `[GNUPG:] ` prefix are ignored: they are not status lines.
    public static func isValidSignature(statusOutput: String, exitStatus: Int32) -> Bool {
        guard exitStatus == 0 else { return false }
        var good = 0
        var valid = 0
        for line in statusOutput.split(separator: "\n", omittingEmptySubsequences: true) {
            guard line.hasPrefix(prefix) else { continue }
            let keyword = line.dropFirst(prefix.count).prefix { $0 != " " }
            if rejecting.contains(keyword) { return false }
            if keyword == "GOODSIG" { good += 1 }
            if keyword == "VALIDSIG" { valid += 1 }
        }
        return good == 1 && valid == 1
    }
}
