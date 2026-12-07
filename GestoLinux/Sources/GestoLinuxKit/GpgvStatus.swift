/// Reads the `--status-fd` output of `gpgv` (issue #206). The exit status alone is not trusted: a signature
/// counts only if gpgv also reported exactly one good and one valid signature and nothing that speaks against it.
/// The signer must also be the key the install pins (`signerFingerprint` is compared by the caller). Pure: no imports.
public enum GpgvStatus {
    private static let prefix = "[GNUPG:] "
    private static let rejecting: Set<Substring> = [
        "BADSIG", "ERRSIG", "EXPSIG", "EXPKEYSIG", "REVKEYSIG", "NO_PUBKEY", "NODATA", "FAILURE",
    ]

    /// Valid only with exit status 0, exactly one `VALIDSIG` and one `GOODSIG` line, and none of `BADSIG`,
    /// `ERRSIG`, `EXPSIG`, `EXPKEYSIG`, `REVKEYSIG`, `NO_PUBKEY`, `NODATA`, `FAILURE`. Lines without the
    /// `[GNUPG:] ` prefix are ignored: they are not status lines.
    public static func isValidSignature(statusOutput: String, exitStatus: Int32) -> Bool {
        signerFingerprint(statusOutput: statusOutput, exitStatus: exitStatus) != nil
    }

    /// The primary-key fingerprint of the signer of a valid signature (the last field of `VALIDSIG`, which gpgv
    /// prints for a subkey too); `nil` whenever `isValidSignature` is false or the field is not a fingerprint.
    public static func signerFingerprint(statusOutput: String, exitStatus: Int32) -> String? {
        guard exitStatus == 0 else { return nil }
        var good = 0
        var valid = 0
        var primary: Substring?
        for line in statusOutput.split(separator: "\n", omittingEmptySubsequences: true) {
            guard line.hasPrefix(prefix) else { continue }
            let keyword = line.dropFirst(prefix.count).prefix { $0 != " " }
            if rejecting.contains(keyword) { return nil }
            if keyword == "GOODSIG" { good += 1 }
            if keyword == "VALIDSIG" {
                valid += 1
                primary = line.split(separator: " ").last
            }
        }
        guard good == 1, valid == 1, let primary, isFingerprint(String(primary)) else { return nil }
        return String(primary)
    }

    /// Exactly 40 uppercase hex digits: the form gpgv prints and the fingerprint file of an install holds.
    public static func isFingerprint(_ text: String) -> Bool {
        text.utf8.count == 40 && text.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x46) }
    }
}
