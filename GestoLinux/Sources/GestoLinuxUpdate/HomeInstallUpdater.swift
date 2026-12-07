#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit

/// Replaces a home installation (`~/.local/opt/gesto`) without root (issue #206): the verified tree sits in a work
/// folder next to the install folder, one `renameat2(RENAME_EXCHANGE)` swaps the two, and a detached script
/// removes the work folder (now holding the old version) and starts the new Gesto once the old one has quit.
public final class HomeInstallUpdater: UpdateInstaller, Sendable {
    private let inspector: LinuxInstallInspector
    private let environment: [String: String]
    private let launchRelaunch: @Sendable (LinuxRelaunchHelper.Arguments) throws -> Void

    public init(
        inspector: LinuxInstallInspector,
        environment: [String: String],
        launchRelaunch: @escaping @Sendable (LinuxRelaunchHelper.Arguments) throws -> Void = LinuxRelaunchHelper.launch
    ) {
        self.inspector = inspector
        self.environment = environment
        self.launchRelaunch = launchRelaunch
    }

    public func blocker() -> UpdateInstallBlocker? {
        inspector.blocker()
    }

    /// A new private folder (0700) next to the install folder, so the swap stays on one file system. Stale work
    /// folders of earlier runs, recognised by their exact name and owned by this user, are removed first.
    public func makeWorkDirectory() throws -> URL {
        guard let prefix = inspector.prefix else { throw UpdateInstallFailure.storageFailed }
        let parent = URL(fileURLWithPath: prefix).deletingLastPathComponent().path
        removeStaleWorkDirectories(in: parent)
        var template = Array((parent + "/" + LinuxRelaunchScript.workDirectoryPrefix + "XXXXXX").utf8CString)
        guard let created = mkdtemp(&template) else { throw UpdateInstallFailure.storageFailed }
        let path = String(cString: created)
        guard chmod(path, 0o700) == 0 else {
            try? FileManager.default.removeItem(atPath: path)
            throw UpdateInstallFailure.storageFailed
        }
        return URL(fileURLWithPath: path)
    }

    /// Swaps the verified tree with the install folder and starts the relaunch script. If anything fails after the
    /// swap, the swap is undone. On success the work folder stays: it holds the old version until the script removes it.
    public func install(_ update: VerifiedUpdate, workDirectory: URL) async throws {
        guard let prefix = inspector.prefix,
              let lockFile = LinuxPaths.runtimeLockFile(environment: environment) else {
            throw UpdateInstallFailure.installFailed
        }
        let newTree = update.appURL.path
        guard Self.isRealDirectory(newTree), Self.versionFile(in: newTree) == update.version else {
            throw UpdateInstallFailure.installFailed
        }

        try RenameExchange.exchange(newTree, prefix)

        let executable = prefix + "/bin/gesto"
        guard Self.isExecutableRegularFile(executable) else {
            try? RenameExchange.exchange(newTree, prefix)
            throw UpdateInstallFailure.installFailed
        }
        do {
            try launchRelaunch(LinuxRelaunchHelper.Arguments(
                lockFile: lockFile,
                gestoExecutable: executable,
                workDirectory: workDirectory.path,
                maximumWaitSeconds: LinuxRelaunchScript.maximumWaitSeconds
            ))
        } catch {
            try? RenameExchange.exchange(newTree, prefix)
            throw UpdateInstallFailure.installFailed
        }
    }

    /// Deletes the folder. Idempotent, never throws.
    public func discard(workDirectory: URL) {
        try? FileManager.default.removeItem(at: workDirectory)
    }

    // MARK: Helpers

    private func removeStaleWorkDirectories(in parent: String) {
        let files = FileManager.default
        guard let names = try? files.contentsOfDirectory(atPath: parent) else { return }
        for name in names where LinuxRelaunchScript.isWorkDirectoryName(name) {
            let path = parent + "/" + name
            var info = stat()
            guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == getuid() else { continue }
            try? files.removeItem(atPath: path)
        }
    }

    private static func isRealDirectory(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
    }

    private static func isExecutableRegularFile(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG && info.st_mode & S_IXUSR != 0
    }

    private static func versionFile(in tree: String) -> ReleaseVersion? {
        let text = try? String(contentsOfFile: tree + "/share/gesto/version", encoding: .utf8)
        return LinuxPaths.releaseVersion(fileText: text)
    }
}
#endif
