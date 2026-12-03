#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxUpdate

@Suite("HomeInstallUpdater")
struct HomeInstallUpdaterTests {
    private let version = ReleaseVersion(major: 1, minor: 2, patch: 3)!

    /// `root/opt/gesto` is the install folder; `root/run` holds the lock file.
    private struct Sandbox {
        let root: URL
        var prefix: URL { root.appendingPathComponent("opt/gesto") }
        var environment: [String: String] { ["XDG_RUNTIME_DIR": root.appendingPathComponent("run").path, "HOME": root.path] }

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-home-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root.appendingPathComponent("run"), withIntermediateDirectories: true)
            try Self.makeTree(prefix, version: "1.0.0", gestoBody: "#!/bin/sh\necho old\n")
        }

        static func makeTree(_ url: URL, version: String, gestoBody: String?, executable: Bool = true) throws {
            let files = FileManager.default
            try files.createDirectory(at: url.appendingPathComponent("bin"), withIntermediateDirectories: true)
            try files.createDirectory(at: url.appendingPathComponent("share/gesto"), withIntermediateDirectories: true)
            try (version + "\n").write(to: url.appendingPathComponent("share/gesto/version"), atomically: true, encoding: .utf8)
            if let gestoBody {
                let gesto = url.appendingPathComponent("bin/gesto")
                try gestoBody.write(to: gesto, atomically: true, encoding: .utf8)
                try files.setAttributes([.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: gesto.path)
            }
        }

        func updater(launch: @escaping @Sendable (LinuxRelaunchHelper.Arguments) throws -> Void = { _ in }) -> HomeInstallUpdater {
            let inspector = LinuxInstallInspector(executablePath: prefix.path + "/bin/gesto", environment: environment)
            return HomeInstallUpdater(inspector: inspector, environment: environment, launchRelaunch: launch)
        }

        func readVersion(of tree: URL) throws -> String {
            try String(contentsOf: tree.appendingPathComponent("share/gesto/version"), encoding: .utf8)
        }

        func cleanUp() { try? FileManager.default.removeItem(at: root) }
    }

    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [LinuxRelaunchHelper.Arguments] = []
        var arguments: [LinuxRelaunchHelper.Arguments] { lock.withLock { stored } }
        func record(_ value: LinuxRelaunchHelper.Arguments) { lock.withLock { stored.append(value) } }
    }

    /// Makes a work folder with the verified new tree below it, as the verifier leaves it.
    private func prepare(_ sandbox: Sandbox, updater: HomeInstallUpdater, gestoBody: String? = "#!/bin/sh\necho new\n", executable: Bool = true) throws -> (VerifiedUpdate, URL) {
        let work = try updater.makeWorkDirectory()
        let tree = work.appendingPathComponent("unpacked/gesto-1.2.3")
        try Sandbox.makeTree(tree, version: "1.2.3", gestoBody: gestoBody, executable: executable)
        return (VerifiedUpdate(appURL: tree, version: version), work)
    }

    @Test("the work folder is a private sibling of the install folder")
    func theWorkDirectoryIsAPrivateSibling() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let work = try sandbox.updater().makeWorkDirectory()
        #expect(work.deletingLastPathComponent().path == sandbox.prefix.deletingLastPathComponent().path)
        #expect(LinuxRelaunchScript.isWorkDirectoryName(work.lastPathComponent))
        let attributes = try FileManager.default.attributesOfItem(atPath: work.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    }

    @Test("only exact stale work folders are removed")
    func onlyExactStaleWorkDirectoriesAreRemoved() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let parent = sandbox.prefix.deletingLastPathComponent()
        let files = FileManager.default
        let stale = parent.appendingPathComponent(".gesto-update-aB3dE9")
        let near = parent.appendingPathComponent(".gesto-update-abc")
        let other = parent.appendingPathComponent("keep-me")
        let staleFile = parent.appendingPathComponent(".gesto-update-FILE12")
        for folder in [stale, near, other] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        try "x".write(to: staleFile, atomically: true, encoding: .utf8)
        let link = parent.appendingPathComponent(".gesto-update-LINK12")
        try files.createSymbolicLink(at: link, withDestinationURL: other)
        _ = try sandbox.updater().makeWorkDirectory()
        #expect(!files.fileExists(atPath: stale.path))
        #expect(files.fileExists(atPath: near.path))
        #expect(files.fileExists(atPath: other.path))
        #expect(files.fileExists(atPath: staleFile.path))
        #expect(files.fileExists(atPath: other.path), "the target of a link is untouched")
        #expect((try? files.destinationOfSymbolicLink(atPath: link.path)) != nil)
    }

    @Test("the swap puts the new version in place and leaves the old one in the work folder")
    func installSwapsAndLeavesTheOldVersionInTheWorkDirectory() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let recorder = Recorder()
        let updater = sandbox.updater { recorder.record($0) }
        let (update, work) = try prepare(sandbox, updater: updater)
        try await updater.install(update, workDirectory: work)
        #expect(try sandbox.readVersion(of: sandbox.prefix) == "1.2.3\n")
        #expect(try sandbox.readVersion(of: update.appURL) == "1.0.0\n")
        let launched = try #require(recorder.arguments.first)
        #expect(launched.gestoExecutable == sandbox.prefix.path + "/bin/gesto")
        #expect(launched.workDirectory == work.path)
        #expect(launched.lockFile == sandbox.root.path + "/run/gesto.lock")
        #expect(launched.maximumWaitSeconds == LinuxRelaunchScript.maximumWaitSeconds)
    }

    @Test("a failing relaunch start swaps back")
    func aFailedHelperLaunchSwapsBack() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        struct Boom: Error {}
        let updater = sandbox.updater { _ in throw Boom() }
        let (update, work) = try prepare(sandbox, updater: updater)
        await #expect(throws: UpdateInstallFailure.installFailed) { try await updater.install(update, workDirectory: work) }
        #expect(try sandbox.readVersion(of: sandbox.prefix) == "1.0.0\n")
        #expect(try sandbox.readVersion(of: update.appURL) == "1.2.3\n")
    }

    @Test("a new tree without an executable gesto swaps back and starts nothing")
    func aMissingGestoAfterTheSwapSwapsBack() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let recorder = Recorder()
        let updater = sandbox.updater { recorder.record($0) }
        for body in [nil, "#!/bin/sh\n"] as [String?] {
            let (update, work) = try prepare(sandbox, updater: updater, gestoBody: body, executable: false)
            await #expect(throws: UpdateInstallFailure.installFailed) { try await updater.install(update, workDirectory: work) }
            #expect(try sandbox.readVersion(of: sandbox.prefix) == "1.0.0\n")
        }
        #expect(recorder.arguments.isEmpty)
    }

    @Test("a version file that differs from the verified version stops before the swap")
    func aWrongVersionFileStopsBeforeTheSwap() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let updater = sandbox.updater()
        let (update, work) = try prepare(sandbox, updater: updater)
        try "9.9.9\n".write(to: update.appURL.appendingPathComponent("share/gesto/version"), atomically: true, encoding: .utf8)
        await #expect(throws: UpdateInstallFailure.installFailed) { try await updater.install(update, workDirectory: work) }
        #expect(try sandbox.readVersion(of: sandbox.prefix) == "1.0.0\n")
    }

    @Test("without a lock file path nothing is swapped")
    func noLockFileNoSwap() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let inspector = LinuxInstallInspector(executablePath: sandbox.prefix.path + "/bin/gesto", environment: [:])
        let updater = HomeInstallUpdater(inspector: inspector, environment: [:], launchRelaunch: { _ in })
        let (update, work) = try prepare(sandbox, updater: sandbox.updater())
        await #expect(throws: UpdateInstallFailure.installFailed) { try await updater.install(update, workDirectory: work) }
        #expect(try sandbox.readVersion(of: sandbox.prefix) == "1.0.0\n")
    }

    @Test("discarding is idempotent")
    func discardIsIdempotent() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let updater = sandbox.updater()
        let work = try updater.makeWorkDirectory()
        updater.discard(workDirectory: work)
        updater.discard(workDirectory: work)
        #expect(!FileManager.default.fileExists(atPath: work.path))
    }
}
#endif
