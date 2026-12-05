#if os(Linux)
import Foundation
import GestoCore
import Testing
@testable import GestoLinuxUpdate

@Suite("LinuxUpdateVerifier")
struct LinuxUpdateVerifierTests {
    private let current = ReleaseVersion(major: 1, minor: 2, patch: 2)!
    private let expected = ReleaseVersion(major: 1, minor: 2, patch: 3)!

    /// A work directory with a signing key, its public keyring and helpers to make signed archives.
    private final class Rig {
        let work: URL
        let keyring: URL
        let gnupg: TestGnuPG
        /// The fingerprint the install pins: the primary key of `gnupg`.
        let fingerprint: URL
        var archive: URL { work.appendingPathComponent("gesto-1.2.3-linux-amd64.tar.gz") }
        var signature: URL { work.appendingPathComponent("gesto-1.2.3-linux-amd64.tar.gz.sig") }

        init() throws {
            work = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-verify-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            keyring = work.appendingPathComponent("keyring.gpg")
            gnupg = try TestGnuPG()
            try gnupg.exportPublicKey(to: keyring)
            fingerprint = work.appendingPathComponent("update-key.fingerprint")
            try (gnupg.primaryFingerprint() + "\n").write(to: fingerprint, atomically: true, encoding: .utf8)
        }

        func signedArchive(_ items: [TestTarWriter.Item]) throws {
            try TestTarWriter.writeArchive(items, to: archive)
            try gnupg.detachSign(archive, to: signature)
        }

        func cleanUp() {
            gnupg.cleanUp()
            try? FileManager.default.removeItem(at: work)
        }
    }

    private func verify(
        _ rig: Rig,
        signature: URL?? = nil,
        keyring: URL? = nil,
        fingerprint: URL? = nil,
        expected: ReleaseVersion? = nil
    ) async -> Result<VerifiedUpdate, UpdateInstallFailure> {
        let verifier = LinuxUpdateVerifier(keyringPath: (keyring ?? rig.keyring).path, fingerprintPath: (fingerprint ?? rig.fingerprint).path)
        let work = rig.work.appendingPathComponent("run-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let download = DownloadedUpdate(archive: rig.archive, signature: signature ?? rig.signature)
        do {
            return .success(try await verifier.verify(download, in: work, expectedVersion: expected ?? self.expected, currentVersion: current))
        } catch let failure as UpdateInstallFailure {
            return .failure(failure)
        } catch {
            Issue.record("unexpected error: \(error)")
            return .failure(.installFailed)
        }
    }

    private func failure(_ result: Result<VerifiedUpdate, UpdateInstallFailure>) -> UpdateInstallFailure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    @Test("a signed release archive is verified and unpacked")
    func aSignedReleaseArchiveIsVerified() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        let result = await verify(rig)
        guard case .success(let update) = result else { Issue.record("expected success, got \(result)"); return }
        #expect(update.version == expected)
        #expect(update.appURL.lastPathComponent == "gesto-1.2.3")
        #expect(FileManager.default.isExecutableFile(atPath: update.appURL.appendingPathComponent("bin/gesto").path))
        let work = update.appURL.deletingLastPathComponent().deletingLastPathComponent()
        #expect(!FileManager.default.fileExists(atPath: work.appendingPathComponent("update.tar").path))
        #expect(!FileManager.default.fileExists(atPath: work.appendingPathComponent("gpgv-status").path))
    }

    @Test("a flipped bit in the archive is signatureInvalid")
    func aFlippedBitIsSignatureInvalid() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        var bytes = try Data(contentsOf: rig.archive)
        bytes[bytes.count / 2] ^= 0x01
        try bytes.write(to: rig.archive)
        #expect(failure(await verify(rig)) == .signatureInvalid)
    }

    @Test("a signature by another key is signatureInvalid")
    func aSignatureByAnotherKeyIsSignatureInvalid() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        let other = try TestGnuPG()
        defer { other.cleanUp() }
        try TestTarWriter.writeArchive(TestTarWriter.releaseItems(version: "1.2.3"), to: rig.archive)
        try other.detachSign(rig.archive, to: rig.signature)
        #expect(failure(await verify(rig)) == .signatureInvalid)
    }

    @Test("a missing keyring is signatureInvalid")
    func aMissingKeyringIsSignatureInvalid() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        #expect(failure(await verify(rig, keyring: rig.work.appendingPathComponent("no-such.gpg"))) == .signatureInvalid)
    }

    @Test("a missing signature is signatureInvalid")
    func aMissingSignatureIsSignatureInvalid() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        #expect(failure(await verify(rig, signature: .some(nil))) == .signatureInvalid)
        try FileManager.default.removeItem(at: rig.signature)
        #expect(failure(await verify(rig)) == .signatureInvalid)
    }

    @Test("a symbolic link entry is invalidArchive")
    func aSymlinkEntryIsInvalidArchive() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3") + [.symlink("gesto-1.2.3/share/link", to: "/etc")])
        #expect(failure(await verify(rig)) == .invalidArchive)
    }

    @Test("a regular file named like a folder is invalidArchive, because tar would make a folder of it")
    func aTrailingSlashFileIsInvalidArchive() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3") + [.file("gesto-1.2.3/share/gesto/update-key.gpg/")])
        #expect(failure(await verify(rig)) == .invalidArchive)
    }

    @Test("a signature by a key that the keyring holds but the install does not pin is signatureInvalid")
    func aSignatureByAnUnpinnedKeyIsSignatureInvalid() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        let other = try TestGnuPG()
        defer { other.cleanUp() }
        // The keyring holds both keys (a concatenated binary keyring); only rig's key is pinned.
        let otherKey = rig.work.appendingPathComponent("other.gpg")
        try other.exportPublicKey(to: otherKey)
        try (Data(contentsOf: rig.keyring) + Data(contentsOf: otherKey)).write(to: rig.keyring)

        try TestTarWriter.writeArchive(TestTarWriter.releaseItems(version: "1.2.3"), to: rig.archive)
        try other.detachSign(rig.archive, to: rig.signature)
        #expect(failure(await verify(rig)) == .signatureInvalid)

        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        #expect(failure(await verify(rig)) == nil)
    }

    @Test("a missing or malformed fingerprint file is signatureInvalid")
    func aBadPinIsSignatureInvalid() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        #expect(failure(await verify(rig, fingerprint: rig.work.appendingPathComponent("missing"))) == .signatureInvalid)
        let malformed = rig.work.appendingPathComponent("malformed.fingerprint")
        try "4c6d8c4a10612ba445224b2f44144a822ab33d4d\n".write(to: malformed, atomically: true, encoding: .utf8)
        #expect(failure(await verify(rig, fingerprint: malformed)) == .signatureInvalid)
    }

    @Test("a dot-dot entry is invalidArchive")
    func aDotDotEntryIsInvalidArchive() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3") + [.file("gesto-1.2.3/../escape")])
        #expect(failure(await verify(rig)) == .invalidArchive)
        #expect(!FileManager.default.fileExists(atPath: rig.work.appendingPathComponent("escape").path))
    }

    @Test("a missing binary is invalidArchive")
    func aMissingBinaryIsInvalidArchive() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3", omitting: ["bin/gesto-update"]))
        #expect(failure(await verify(rig)) == .invalidArchive)
    }

    @Test("a binary without the executable bit is invalidArchive")
    func aNonExecutableBinaryIsInvalidArchive() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3", nonExecutable: ["bin/gesto-agent"]))
        #expect(failure(await verify(rig)) == .invalidArchive)
    }

    @Test("a correctly signed file that is not gzip is invalidArchive")
    func notGzipIsInvalidArchive() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try Data("this is not gzip".utf8).write(to: rig.archive)
        try rig.gnupg.detachSign(rig.archive, to: rig.signature)
        #expect(failure(await verify(rig)) == .invalidArchive)
    }

    @Test("a different version in the file is versionMismatch")
    func aWrongVersionIsVersionMismatch() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3", versionText: "1.2.4\n"))
        #expect(failure(await verify(rig)) == .versionMismatch)
    }

    @Test("a version that is not newer is versionMismatch")
    func anOlderVersionIsVersionMismatch() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        let verifier = LinuxUpdateVerifier(keyringPath: rig.keyring.path, fingerprintPath: rig.fingerprint.path)
        let work = rig.work.appendingPathComponent("same")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        await #expect(throws: UpdateInstallFailure.versionMismatch) {
            _ = try await verifier.verify(
                DownloadedUpdate(archive: rig.archive, signature: rig.signature), in: work, expectedVersion: expected, currentVersion: expected
            )
        }
    }

    @Test("a missing version file is versionMismatch")
    func aMissingVersionFileIsVersionMismatch() async throws {
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3", versionText: "v1.2.3\n"))
        #expect(failure(await verify(rig)) == .versionMismatch)
    }

    @Test("the readable listing stops at the first end block and rejects a truncated file")
    func listingReader() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-listing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let tar = TestTarWriter.tar([.directory("gesto-1.2.3"), .file("gesto-1.2.3/a", String(repeating: "z", count: 700))])
        let whole = dir.appendingPathComponent("whole.tar")
        try tar.write(to: whole)
        let entries = try LinuxUpdateVerifier.readEntries(tarPath: whole.path)
        #expect(entries.map(\.path) == ["gesto-1.2.3", "gesto-1.2.3/a"])
        #expect(entries.map(\.size) == [0, 700])
        let truncated = dir.appendingPathComponent("truncated.tar")
        try tar.prefix(512 * 2).write(to: truncated)
        #expect(throws: UpdateInstallFailure.invalidArchive) { _ = try LinuxUpdateVerifier.readEntries(tarPath: truncated.path) }
        #expect(throws: UpdateInstallFailure.invalidArchive) { _ = try LinuxUpdateVerifier.readEntries(tarPath: dir.appendingPathComponent("none").path) }
    }

    @Test("the GnuPG home of the user is never touched")
    func theUsersGnupgHomeIsNeverTouched() async throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gnupg")
        let before = FileManager.default.fileExists(atPath: home.path)
        let rig = try Rig()
        defer { rig.cleanUp() }
        try rig.signedArchive(TestTarWriter.releaseItems(version: "1.2.3"))
        _ = await verify(rig)
        #expect(FileManager.default.fileExists(atPath: home.path) == before)
    }
}
#endif
