import Testing
@testable import GestoLinuxKit

@Suite("GpgvStatus")
struct GpgvStatusTests {
    /// Output of a real `gpgv --status-fd` run (issue #203 spike).
    private let good = """
    [GNUPG:] NEWSIG
    [GNUPG:] KEY_CONSIDERED F6EDBA21D1330783805F67895DCC4F354A0575E8 0
    [GNUPG:] SIG_ID DC0zZBykt6hjNFonGaN7REHojx8 2026-12-03 1796292611
    [GNUPG:] GOODSIG 5DCC4F354A0575E8 spike@example.invalid
    [GNUPG:] VALIDSIG F6EDBA21D1330783805F67895DCC4F354A0575E8 2026-12-03 1796292611 0 4 0 22 8 00 F6EDBA21D1330783805F67895DCC4F354A0575E8
    """

    @Test("a good signature with exit status 0 is valid")
    func aGoodSignatureWithExitZeroIsValid() {
        #expect(GpgvStatus.isValidSignature(statusOutput: good, exitStatus: 0))
        #expect(GpgvStatus.isValidSignature(statusOutput: good + "\n", exitStatus: 0))
    }

    @Test("bad, error, expired, revoked and missing-key reports are invalid", arguments: [
        "BADSIG", "ERRSIG", "EXPSIG", "EXPKEYSIG", "REVKEYSIG", "NO_PUBKEY", "NODATA", "FAILURE",
    ])
    func badErrExpiredRevokedOrMissingKeyAreInvalid(keyword: String) {
        #expect(!GpgvStatus.isValidSignature(statusOutput: good + "\n[GNUPG:] \(keyword) 5DCC4F354A0575E8 x", exitStatus: 0))
        let only = "[GNUPG:] \(keyword) 5DCC4F354A0575E8 x"
        #expect(!GpgvStatus.isValidSignature(statusOutput: only, exitStatus: 0))
    }

    @Test("a non-zero exit status is invalid even with good lines")
    func nonZeroExitIsInvalid() {
        #expect(!GpgvStatus.isValidSignature(statusOutput: good, exitStatus: 1))
        #expect(!GpgvStatus.isValidSignature(statusOutput: good, exitStatus: 2))
    }

    @Test("two signatures are invalid, and so are a missing GOODSIG or VALIDSIG or empty output")
    func twoSignaturesAreInvalid() {
        #expect(!GpgvStatus.isValidSignature(statusOutput: good + "\n" + good, exitStatus: 0))
        let withoutGood = good.split(separator: "\n").filter { !$0.contains("GOODSIG") }.joined(separator: "\n")
        #expect(!GpgvStatus.isValidSignature(statusOutput: withoutGood, exitStatus: 0))
        let withoutValid = good.split(separator: "\n").filter { !$0.contains("VALIDSIG") }.joined(separator: "\n")
        #expect(!GpgvStatus.isValidSignature(statusOutput: withoutValid, exitStatus: 0))
        #expect(!GpgvStatus.isValidSignature(statusOutput: "", exitStatus: 0))
    }

    @Test("lines without the status prefix are ignored")
    func linesWithoutThePrefixAreIgnored() {
        let noise = "gpgv: BADSIG in a human message\nGOODSIG not a status line\n"
        #expect(GpgvStatus.isValidSignature(statusOutput: noise + good, exitStatus: 0))
        #expect(!GpgvStatus.isValidSignature(statusOutput: "GOODSIG x\nVALIDSIG y", exitStatus: 0))
    }


    @Test("the signer is the primary fingerprint, the last field of VALIDSIG")
    func signerIsThePrimaryFingerprint() {
        let primary = "4C6D8C4A10612BA445224B2F44144A822AB33D4D"
        let subkey = "196856C2C7831E8249340025F4135CA3DC47A06E"
        let status = "[GNUPG:] GOODSIG F4135CA3DC47A06E b@x.invalid\n"
            + "[GNUPG:] VALIDSIG \(subkey) 2026-12-05 1796458643 0 4 0 22 8 00 \(primary)\n"
        #expect(GpgvStatus.signerFingerprint(statusOutput: status, exitStatus: 0) == primary)
        #expect(GpgvStatus.signerFingerprint(statusOutput: status, exitStatus: 2) == nil)
        #expect(GpgvStatus.signerFingerprint(statusOutput: status + "[GNUPG:] BADSIG x\n", exitStatus: 0) == nil)
        #expect(GpgvStatus.signerFingerprint(statusOutput: status.replacingOccurrences(of: primary, with: "short"), exitStatus: 0) == nil)
    }

    @Test("a fingerprint is 40 uppercase hex digits")
    func fingerprintForm() {
        #expect(GpgvStatus.isFingerprint("4C6D8C4A10612BA445224B2F44144A822AB33D4D"))
        #expect(!GpgvStatus.isFingerprint("4c6d8c4a10612ba445224b2f44144a822ab33d4d"))
        #expect(!GpgvStatus.isFingerprint("4C6D8C4A10612BA445224B2F44144A822AB33D4"))
        #expect(!GpgvStatus.isFingerprint("4C6D8C4A10612BA445224B2F44144A822AB33D4D\n"))
        #expect(!GpgvStatus.isFingerprint(""))
    }
}
