import Testing
@testable import GestoCore

@Suite("ReleaseVersion")
struct ReleaseVersionTests {
    @Test func parsesPlainAndPrefixed() {
        let plain = ReleaseVersion("1.2.3")
        let prefixed = ReleaseVersion("v1.2.3")
        #expect(plain?.major == 1)
        #expect(plain?.minor == 2)
        #expect(plain?.patch == 3)
        #expect(plain == prefixed)
    }

    @Test func parsesZeros() {
        #expect(ReleaseVersion("0.0.0") == ReleaseVersion(major: 0, minor: 0, patch: 0))
        #expect(ReleaseVersion("v0.10.0") == ReleaseVersion(major: 0, minor: 10, patch: 0))
    }

    @Test(arguments: [
        "", "v", "1.2", "1.2.3.4", "V1.2.3", "01.2.3", "1.02.3", "1.2.03",
        "+1.2.3", "-1.2.3", "1.2.3-rc1", "1.2.3+5", " 1.2.3", "1.2.3\n",
        "\u{FF11}.2.3", "1..3", "99999999999999999999.0.0",
        "vv1.2.3", "v 1.2.3", "v1.2.3 ", "1.2.3.", "9223372036854775808.0.0", "\u{FF10}.0.0",
    ])
    func rejectsInvalid(_ input: String) {
        #expect(ReleaseVersion(input) == nil)
    }

    @Test func ordersNumerically() throws {
        let a = try #require(ReleaseVersion("0.9.9"))
        let b = try #require(ReleaseVersion("0.10.0"))
        let c = try #require(ReleaseVersion("1.0.0"))
        #expect(a < b)
        #expect(b < c)
        let patchOne = try #require(ReleaseVersion("1.2.3"))
        let patchTwo = try #require(ReleaseVersion("1.2.4"))
        let patchOneAgain = try #require(ReleaseVersion("1.2.3"))
        #expect(patchOne < patchTwo)
        #expect(!(patchOne < patchOneAgain))
    }

    @Test func parsesTheLargestInteger() {
        #expect(ReleaseVersion("9223372036854775807.0.0")?.major == Int.max)
    }

    @Test func majorDominatesTheOrder() throws {
        let older = try #require(ReleaseVersion("1.99.99"))
        let newer = try #require(ReleaseVersion("2.0.0"))
        #expect(older < newer)
        #expect(!(newer < older))
        #expect(older != newer)
        let prefixed = try #require(ReleaseVersion("v2.0.0"))
        #expect(Set([older, newer, prefixed]).count == 2)
    }

    @Test func descriptionHasNoPrefix() {
        #expect(ReleaseVersion("v1.2.3")?.description == "1.2.3")
    }

    @Test func memberwiseRejectsNegative() {
        #expect(ReleaseVersion(major: -1, minor: 0, patch: 0) == nil)
        #expect(ReleaseVersion(major: 0, minor: -1, patch: 0) == nil)
        #expect(ReleaseVersion(major: 0, minor: 0, patch: -1) == nil)
    }
}
