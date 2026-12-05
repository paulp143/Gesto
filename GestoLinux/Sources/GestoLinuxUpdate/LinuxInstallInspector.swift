#if os(Linux)
import Glibc
import GestoCore
import GestoLinuxKit

/// Reads the facts of the running installation once (issue #207): where it lives, whether it carries the
/// update key and a version, and whether this user could replace it. It only reads: no network, no writes.
public struct LinuxInstallInspector: Sendable {
    /// The install prefix (the folder with `bin` and `share`), or `nil` if the executable is not in a `bin` folder.
    public let prefix: String?
    private let executablePath: String
    private let home: String?

    /// `executablePath` is `readlink("/proc/self/exe")` of the caller; `environment` supplies `HOME`.
    public init(executablePath: String, environment: [String: String]) {
        self.executablePath = executablePath
        prefix = LinuxPaths.installPrefix(executablePath: executablePath)
        home = environment["HOME"]
    }

    /// `true` for the .deb in `/usr`: it is updated with `apt`, never by Gesto itself.
    public var isDebianPackage: Bool {
        prefix.map(LinuxUpdateBlockerRules.isDebianPackage) ?? false
    }

    /// Why this installation cannot replace itself; `nil` if it can. Without a prefix nothing can be replaced.
    public func blocker() -> UpdateInstallBlocker? {
        guard let prefix else { return .folderNotWritable }
        return LinuxUpdateBlockerRules.blocker(Self.facts(prefix: prefix, home: home, executablePath: executablePath))
    }

    static func facts(prefix: String, home: String?, executablePath: String) -> LinuxInstallFacts {
        let realPrefix = realPath(prefix) ?? prefix
        // A symbolic link in the prefix itself is refused below; the rules compare the resolved places.
        let realHome = home.flatMap(realPath)
        let parent = realPrefix == "/" ? "/" : String(realPrefix[..<(realPrefix.lastIndex(of: "/") ?? realPrefix.startIndex)])
        let parentPath = parent.isEmpty ? "/" : parent

        var status = stat()
        let isOwnedRealDirectory = lstat(prefix, &status) == 0
            && (status.st_mode & S_IFMT) == S_IFDIR
            && status.st_uid == getuid()

        let keyFile = LinuxPaths.updateKeyFile(executablePath: executablePath)
        let fingerprintFile = LinuxPaths.updateFingerprintFile(executablePath: executablePath)
        let versionFile = LinuxPaths.versionFile(executablePath: executablePath)
        let versionText = versionFile.flatMap(readSmallFile)
        let hasVersion = LinuxPaths.releaseVersion(fileText: versionText) != nil

        var filesystem = statvfs()
        let isReadOnly = statvfs(parentPath, &filesystem) == 0 && (filesystem.f_flag & UInt(ST_RDONLY)) != 0

        let canReplace = access(parentPath, W_OK | X_OK) == 0 && access(prefix, W_OK) == 0
            && isPrivateFolder(parentPath)

        return LinuxInstallFacts(
            prefix: realPrefix,
            home: realHome,
            prefixIsOwnedRealDirectory: isOwnedRealDirectory,
            hasUpdateKey: (keyFile.map(isRegularFile) ?? false) && (fingerprintFile.map(isRegularFile) ?? false),
            hasValidVersionFile: hasVersion,
            isOnReadOnlyFileSystem: isReadOnly,
            canReplacePrefix: canReplace,
            hasOnlyGestoEntries: LinuxUpdateBlockerRules.isDedicatedFolder(
                prefix: realPrefix, entries: topLevelEntries(realPrefix)
            )
        )
    }

    /// The parent folder must belong to this user and must not be writable for others. Group write is accepted only
    /// for the user's own group (a private group holds nobody else); the work folder is made inside the parent too.
    private static func isPrivateFolder(_ path: String) -> Bool {
        var status = stat()
        guard stat(path, &status) == 0, status.st_uid == getuid() else { return false }
        if status.st_mode & S_IWOTH != 0 { return false }
        if status.st_mode & S_IWGRP != 0 && status.st_gid != getgid() { return false }
        return true
    }

    /// Names of the entries at the top of a folder, without `.` and `..`; `nil` if the folder cannot be read.
    private static func topLevelEntries(_ path: String) -> [String]? {
        guard let directory = opendir(path) else { return nil }
        defer { closedir(directory) }
        var names: [String] = []
        while let entry = readdir(directory) {
            let name = withUnsafePointer(to: entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
            }
            if name != "." && name != ".." { names.append(name) }
        }
        return names
    }

    private static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private static func isRegularFile(_ path: String) -> Bool {
        var status = stat()
        return stat(path, &status) == 0 && (status.st_mode & S_IFMT) == S_IFREG
    }

    /// At most 64 bytes: a version file is a few characters, anything longer is not one.
    private static func readSmallFile(_ path: String) -> String? {
        let descriptor = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var buffer = [UInt8](repeating: 0, count: 64)
        let count = read(descriptor, &buffer, buffer.count)
        guard count > 0, count < buffer.count else { return nil }
        return String(decoding: buffer[0..<count], as: UTF8.self)
    }
}
#endif
