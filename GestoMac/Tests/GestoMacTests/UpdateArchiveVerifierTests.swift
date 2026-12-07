import Foundation
import GestoCore
import Testing

/// The verification of a downloaded update archive (issue #194), with ad-hoc signed fixtures. The requirement
/// text is injected, so no test needs a certificate or a keychain.
@Suite("Update archive verifier")
struct UpdateArchiveVerifierTests {
    private let requirement = #"identifier "com.gesto.test""#

    private func version(_ text: String) -> ReleaseVersion { ReleaseVersion(text)! }

    /// A folder for one test with a work directory inside it.
    private func makeBase() throws -> (base: URL, work: URL) {
        let base = try SignedAppFixture.makeFolder()
        let work = base.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        return (base, work)
    }

    /// Verifies and returns either the update or the failure, so tests can compare both.
    private func verify(
        _ archive: URL,
        in work: URL,
        requirement: String?,
        expected: String = "1.2.3",
        current: String = "1.2.2"
    ) async -> Result<VerifiedUpdate, UpdateInstallFailure> {
        let verifier = UpdateArchiveVerifier(requirementText: { requirement })
        do {
            return .success(try await verifier.verify(
                DownloadedUpdate(archive: archive), in: work, expectedVersion: version(expected), currentVersion: version(current)
            ))
        } catch let failure as UpdateInstallFailure {
            return .failure(failure)
        } catch {
            Issue.record("unexpected error: \(error)")
            return .failure(.installFailed)
        }
    }

    private func failure(of result: Result<VerifiedUpdate, UpdateInstallFailure>) -> UpdateInstallFailure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    /// A signed `Gesto.app` zipped as `Gesto-1.2.3.zip` in `base`.
    private func makeArchive(
        in base: URL,
        identifier: String = "com.gesto.test",
        appVersion: String = "1.2.3",
        signed: Bool = true,
        prepare: (URL) throws -> Void = { _ in }
    ) throws -> URL {
        let app = try SignedAppFixture.makeApp(in: base, identifier: identifier, version: appVersion, signed: signed)
        try prepare(app)
        let archive = base.appendingPathComponent("Gesto-1.2.3.zip")
        try SignedAppFixture.zip(app, to: archive)
        try FileManager.default.removeItem(at: app)
        return archive
    }

    // MARK: success

    @Test("a correctly signed app of the announced, newer version is accepted")
    func accepted() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base)
        let result = await verify(archive, in: work, requirement: requirement)
        let update = try result.get()
        #expect(update.version == version("1.2.3"))
        #expect(update.appURL.lastPathComponent == "Gesto.app")
        #expect(update.appURL.deletingLastPathComponent().lastPathComponent == UpdateArchiveVerifier.extractedFolderName)
        #expect(FileManager.default.fileExists(atPath: update.appURL.appendingPathComponent("Contents/Info.plist").path))
    }

    // MARK: signature

    @Test("an app that does not satisfy the requirement is refused")
    func wrongRequirement() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base)
        let pinned = #"identifier "com.gesto.test" and certificate root = H"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa""#
        #expect(failure(of: await verify(archive, in: work, requirement: pinned)) == .signatureInvalid)
    }

    @Test("an app with another bundle identifier is refused")
    func wrongIdentifier() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base, identifier: "com.other.app")
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .signatureInvalid)
    }

    @Test("an unsigned app is refused")
    func unsigned() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base, signed: false)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .signatureInvalid)
    }

    @Test("an executable changed after signing is refused")
    func tamperedExecutable() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base) { try SignedAppFixture.tamperWithExecutable(of: $0) }
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .signatureInvalid)
    }

    @Test("an Info.plist changed after signing is refused before its version is believed")
    func tamperedInfoPlist() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base) { try SignedAppFixture.writeInfoPlist(of: $0, version: "1.2.4") }
        // The announced version matches the forged one, so only the signature can catch it.
        #expect(failure(of: await verify(archive, in: work, requirement: requirement, expected: "1.2.4")) == .signatureInvalid)
    }

    @Test("without a requirement, or with one that is not valid, nothing is accepted")
    func noUsableRequirement() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base)
        #expect(failure(of: await verify(archive, in: work, requirement: nil)) == .signatureInvalid)
        #expect(failure(of: await verify(archive, in: work, requirement: "this is not a requirement")) == .signatureInvalid)
    }

    // MARK: version

    @Test("a version other than the announced one is refused")
    func versionDiffersFromAnnouncement() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base, appVersion: "1.2.4")
        #expect(failure(of: await verify(archive, in: work, requirement: requirement, expected: "1.2.3")) == .versionMismatch)
    }

    @Test("a version that is not newer than the running one is refused")
    func versionNotNewer() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement, current: "1.2.3")) == .versionMismatch)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement, current: "2.0.0")) == .versionMismatch)
    }

    // MARK: layout

    @Test("an archive with two apps is refused")
    func twoApps() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let folder = base.appendingPathComponent("two")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try SignedAppFixture.makeApp(in: folder)
        _ = try SignedAppFixture.makeApp(in: folder, name: "Other")
        let archive = base.appendingPathComponent("two.zip")
        try SignedAppFixture.zip(folder, to: archive, keepParent: false)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
    }

    @Test("an app with another name is refused")
    func otherName() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let app = try SignedAppFixture.makeApp(in: base, name: "Other")
        let archive = base.appendingPathComponent("other.zip")
        try SignedAppFixture.zip(app, to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
    }

    @Test("a hidden file next to the app is refused")
    func hiddenFileNextToApp() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let folder = base.appendingPathComponent("hidden")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try SignedAppFixture.makeApp(in: folder)
        try Data("x".utf8).write(to: folder.appendingPathComponent(".DS_Store"))
        let archive = base.appendingPathComponent("hidden.zip")
        try SignedAppFixture.zip(folder, to: archive, keepParent: false)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
    }

    @Test("any symbolic link inside the app is refused, one that leaves it and one that stays")
    func symbolicLinks() async throws {
        for target in ["/etc", "../Info.plist"] {
            let (base, work) = try makeBase()
            defer { try? FileManager.default.removeItem(at: base) }
            let archive = try makeArchive(in: base) { app in
                let resources = app.appendingPathComponent("Contents/Resources")
                try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
                try FileManager.default.createSymbolicLink(
                    atPath: resources.appendingPathComponent("link").path, withDestinationPath: target
                )
            }
            #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive, "link to \(target)")
        }
    }

    @Test("bytes that are not a zip archive are refused")
    func notAZip() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("garbage.zip")
        try Data("this is not a zip archive".utf8).write(to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
    }

    @Test("a missing archive is refused")
    func missingArchive() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let missing = base.appendingPathComponent("missing.zip")
        #expect(failure(of: await verify(missing, in: work, requirement: requirement)) == .invalidArchive)
    }

    @Test("a tool that cannot be started is an invalid archive, not a crash")
    func missingTool() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = try makeArchive(in: base)
        let verifier = UpdateArchiveVerifier(requirementText: { requirement }, ditto: URL(fileURLWithPath: "/no/such/ditto"))
        await #expect(throws: UpdateInstallFailure.invalidArchive) {
            _ = try await verifier.verify(
                DownloadedUpdate(archive: archive), in: work, expectedVersion: version("1.2.3"), currentVersion: version("1.2.2")
            )
        }
    }

    @Test("the version of an app is read from its Info.plist")
    func bundleVersion() throws {
        let base = try SignedAppFixture.makeFolder()
        defer { try? FileManager.default.removeItem(at: base) }
        let app = try SignedAppFixture.makeApp(in: base, version: "3.4.5", signed: false)
        #expect(UpdateArchiveVerifier.bundleVersion(of: app) == version("3.4.5"))
        try SignedAppFixture.writeInfoPlist(of: app, version: "not a version")
        #expect(UpdateArchiveVerifier.bundleVersion(of: app) == nil)
        #expect(UpdateArchiveVerifier.bundleVersion(of: base.appendingPathComponent("Missing.app")) == nil)
    }

    // MARK: zip slip
    // The archive is unpacked before its signature is checked. An entry that writes outside the work directory
    // would act without any signature, so unpacking must keep every entry inside. `ditto` does that today; these
    // tests fail if it ever stops doing so or another tool takes its place.

    /// A work directory and, next to it, a folder that no entry may reach.
    private func makeSlipSetting() throws -> (base: URL, work: URL, outside: URL) {
        let (base, work) = try makeBase()
        let outside = base.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        return (base, work, outside)
    }

    private func nothingArrived(in outside: URL) -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: outside.path)) ?? ["unreadable"]).isEmpty
    }

    @Test("an entry with .. in its path stays inside and the archive is refused")
    func dotDotEntry() async throws {
        let (base, work, outside) = try makeSlipSetting()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("dotdot.zip")
        // From work/extracted, "../../outside" would be base/outside.
        try SignedAppFixture.writeRawZip([
            .init(path: "Gesto.app/Contents/Info.plist", data: Data("x".utf8)),
            .init(path: "../../outside/escape.txt", data: Data("pwned".utf8)),
        ], to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
        #expect(nothingArrived(in: outside))
    }

    @Test("an entry with an absolute path stays inside and the archive is refused")
    func absoluteEntry() async throws {
        let (base, work, outside) = try makeSlipSetting()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("absolute.zip")
        try SignedAppFixture.writeRawZip([
            .init(path: "Gesto.app/Contents/Info.plist", data: Data("x".utf8)),
            .init(path: outside.appendingPathComponent("escape.txt").path, data: Data("pwned".utf8)),
        ], to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
        #expect(nothingArrived(in: outside))
    }

    @Test("a file behind a symbolic link that points outside is not written there and the archive is refused")
    func entryThroughSymbolicLink() async throws {
        let (base, work, outside) = try makeSlipSetting()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("link.zip")
        try SignedAppFixture.writeRawZip([
            .init(path: "Gesto.app/Contents/link", data: Data(outside.path.utf8), isSymbolicLink: true),
            .init(path: "Gesto.app/Contents/link/escape.txt", data: Data("pwned".utf8)),
        ], to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
        #expect(nothingArrived(in: outside))
    }

    @Test("the hand-made archives are real zip files")
    func rawZipIsReadable() async throws {
        // Guards the tests above: a broken writer would also end in invalidArchive, for the wrong reason.
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("plain.zip")
        try SignedAppFixture.writeRawZip([.init(path: "Gesto.app/Contents/marker.txt", data: Data("hello".utf8))], to: archive)
        let target = work.appendingPathComponent("plain")
        try SignedAppFixture.run("/usr/bin/ditto", ["-x", "-k", archive.path, target.path])
        let marker = try String(contentsOf: target.appendingPathComponent("Gesto.app/Contents/marker.txt"), encoding: .utf8)
        #expect(marker == "hello")
    }

    // MARK: layout of the top level

    @Test("a Gesto.app that is a symbolic link is refused, wherever it points")
    func topLevelSymbolicLink() async throws {
        let (base, work, outside) = try makeSlipSetting()
        defer { try? FileManager.default.removeItem(at: base) }
        // A real app outside the work directory that the link points to.
        let elsewhere = try SignedAppFixture.makeApp(in: outside)
        let archive = base.appendingPathComponent("toplink.zip")
        try SignedAppFixture.writeRawZip([
            .init(path: "Gesto.app", data: Data(elsewhere.path.utf8), isSymbolicLink: true),
        ], to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: outside.path)) == ["Gesto.app"], "nothing else arrived")
    }

    @Test("a Gesto.app that is a plain file is refused")
    func topLevelFile() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("file.zip")
        try SignedAppFixture.writeRawZip([.init(path: "Gesto.app", data: Data("not a folder".utf8))], to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
    }

    @Test("an empty archive is refused")
    func emptyArchive() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let archive = base.appendingPathComponent("empty.zip")
        try SignedAppFixture.writeRawZip([], to: archive)
        #expect(failure(of: await verify(archive, in: work, requirement: requirement)) == .invalidArchive)
    }

    // MARK: cancellation

    @Test("cancelling while the archive is unpacked stops the tool and throws CancellationError")
    func cancelWhileUnpacking() async throws {
        let (base, work) = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        // Stands in for a ditto that takes long; `exec` so that stopping the process stops the sleep too.
        let slowTool = base.appendingPathComponent("slow-ditto")
        try "#!/bin/sh\nexec /bin/sleep 30\n".write(to: slowTool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: slowTool.path)
        let verifier = UpdateArchiveVerifier(requirementText: { requirement }, ditto: slowTool)
        let archive = base.appendingPathComponent("any.zip")
        try Data("x".utf8).write(to: archive)
        let expected = version("1.2.3")
        let current = version("1.2.2")
        let task = Task {
            try await verifier.verify(DownloadedUpdate(archive: archive), in: work, expectedVersion: expected, currentVersion: current)
        }
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        task.cancel()
        let result = await task.result
        #expect(ContinuousClock.now - started < .seconds(5))
        if case .failure(let error) = result {
            #expect(error is CancellationError, "a cancel is not reported as a broken archive")
        } else {
            Issue.record("a cancelled verification must not succeed")
        }
    }
}
