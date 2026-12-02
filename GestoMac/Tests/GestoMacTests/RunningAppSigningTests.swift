import Testing

@Suite("Running app signing")
struct RunningAppSigningTests {
    @Test("only a certificate-signed com.gesto.app counts as release-signed")
    func releaseSignedTable() {
        let table: [(identifier: String?, certificates: Int, expected: Bool)] = [
            ("com.gesto.app", 1, true),
            ("com.gesto.app", 3, true),
            // An ad-hoc signature has no certificate.
            ("com.gesto.app", 0, false),
            // Debug builds have their own identifier.
            ("com.gesto.app.debug", 1, false),
            ("com.gesto.app.debug", 0, false),
            ("com.other.app", 2, false),
            (nil, 2, false),
            (nil, 0, false),
        ]
        for row in table {
            #expect(
                RunningAppSigning.isReleaseSigned(identifier: row.identifier, certificateCount: row.certificates) == row.expected,
                "identifier \(row.identifier ?? "nil"), \(row.certificates) certificates"
            )
        }
    }

    @Test("the identifier is the one the release build uses")
    func releaseIdentifier() {
        #expect(RunningAppSigning.releaseBundleIdentifier == "com.gesto.app")
    }

    @Test("the test process is not a release-signed Gesto, so there is no requirement")
    func testProcessHasNoRequirement() {
        #expect(RunningAppSigning.releaseRequirementText() == nil)
    }
}
