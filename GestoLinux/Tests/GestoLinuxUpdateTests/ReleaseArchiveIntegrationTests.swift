#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxUpdate

/// The archive that `scripts/release/make-linux-archive.sh` builds must pass the strict checks of the update
/// helper (issue #209): its own ustar reader, the release layout and a real signature check with gpgv.
@Suite("Release archive")
struct ReleaseArchiveIntegrationTests {
    private let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func makeStage(in root: URL, version: String, fingerprint: String) throws -> URL {
        let files = FileManager.default
        let stage = root.appendingPathComponent("stage")
        try files.createDirectory(at: stage.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try files.createDirectory(at: stage.appendingPathComponent("share/gesto/profiles"), withIntermediateDirectories: true)
        for name in ["gesto", "gesto-agent", "gesto-settings", "gesto-update"] {
            let path = stage.appendingPathComponent("bin/\(name)")
            try "#!/bin/sh\n".write(to: path, atomically: true, encoding: .utf8)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path.path)
        }
        try "{}".write(to: stage.appendingPathComponent("share/gesto/profiles/a.json"), atomically: true, encoding: .utf8)
        let setup = stage.appendingPathComponent("share/gesto/setup-permissions.sh")
        try "#!/bin/sh\n".write(to: setup, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: setup.path)
        try (version + "\n").write(to: stage.appendingPathComponent("share/gesto/version"), atomically: true, encoding: .utf8)
        try "key".write(to: stage.appendingPathComponent("share/gesto/update-key.gpg"), atomically: true, encoding: .utf8)
        try (fingerprint + "\n").write(to: stage.appendingPathComponent("share/gesto/update-key.fingerprint"), atomically: true, encoding: .utf8)
        // make-linux-archive.sh requires the release notes in both languages (issues #243, #266).
        try "# Neuerungen in Gesto\n\n## \(version)\n".write(
            to: stage.appendingPathComponent("share/gesto/ReleaseNotes.md"), atomically: true, encoding: .utf8
        )
        try "# What's New in Gesto\n\n## \(version)\n".write(
            to: stage.appendingPathComponent("share/gesto/ReleaseNotes.en.md"), atomically: true, encoding: .utf8
        )
        // The shipped files of the GNOME Shell extension, as build-linux.sh stages them.
        for name in Self.extensionFiles {
            let target = stage.appendingPathComponent("share/gesto/gnome-extension/\(name)")
            try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: repositoryRoot.appendingPathComponent("GestoLinux/GnomeExtension/\(name)"), to: target)
        }
        return stage
    }

    /// Must hold everything `scripts/release/gnome-extension-files.sh` lists: the script refuses the stage otherwise.
    private static let extensionFiles = [
        "metadata.json", "extension.js", "lib/connection.js", "lib/launcher.js", "lib/menus.js", "lib/overlay.js", "lib/reporter.js",
        "lib/selection.js", "lib/trigger.js", "lib/logic/focus.js", "lib/logic/geometry.js", "lib/logic/menu-state.js",
        "lib/logic/modifiers.js", "lib/logic/replay.js", "lib/logic/retirement.js", "lib/logic/selection-state.js", "lib/logic/trigger-state.js",
        "lib/logic/unredirect.js", "lib/logic/uri.js", "lib/logic/utf8-cut.js", "lib/logic/wire.js",
    ]

    private func runScript(stage: URL, version: String, output: URL) throws -> URL {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [
            repositoryRoot.appendingPathComponent("scripts/release/make-linux-archive.sh").path,
            "--stage", stage.path, "--version", version, "--output", output.path, "--epoch", "1700000000", "--require-key",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        return output.appendingPathComponent("gesto-\(version)-linux-amd64.tar.gz")
    }

    @Test("the script's archive passes the ustar reader, the layout rules and a real signature check")
    func theScriptsArchiveIsAcceptedByTheVerifier() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-release-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let gnupg = try TestGnuPG()
        defer { gnupg.cleanUp() }
        let stage = try makeStage(in: root, version: "1.2.3", fingerprint: try gnupg.primaryFingerprint())
        let archive = try runScript(stage: stage, version: "1.2.3", output: root.appendingPathComponent("out"))

        // The same bytes through the verifier's own steps: first the listing alone.
        let keyring = root.appendingPathComponent("keyring.gpg")
        try gnupg.exportPublicKey(to: keyring)
        let pin = root.appendingPathComponent("pin.fingerprint")
        try (gnupg.primaryFingerprint() + "\n").write(to: pin, atomically: true, encoding: .utf8)
        let signature = root.appendingPathComponent("archive.sig")
        try gnupg.detachSign(archive, to: signature)

        let work = root.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let verifier = LinuxUpdateVerifier(keyringPath: keyring.path, fingerprintPath: pin.path)
        let update = try await verifier.verify(
            DownloadedUpdate(archive: archive, signature: signature), in: work,
            expectedVersion: try #require(ReleaseVersion("1.2.3")), currentVersion: try #require(ReleaseVersion("1.2.2"))
        )
        #expect(update.appURL.lastPathComponent == "gesto-1.2.3")
        let installer = update.appURL.appendingPathComponent("install-user.sh")
        #expect(FileManager.default.isExecutableFile(atPath: installer.path))
        #expect(FileManager.default.fileExists(atPath: update.appURL.appendingPathComponent("share/gesto/profiles/a.json").path))
        #expect(FileManager.default.fileExists(atPath: update.appURL.appendingPathComponent("share/gesto/ReleaseNotes.md").path))
        #expect(FileManager.default.fileExists(atPath: update.appURL.appendingPathComponent("share/gesto/ReleaseNotes.en.md").path))
        for name in Self.extensionFiles {
            let path = update.appURL.appendingPathComponent("share/gesto/gnome-extension/\(name)").path
            let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
            #expect(mode == 0o644, "\(name)")
        }
    }
}
#endif
