#if os(Linux)
import Foundation
import Glibc
import CLinuxUpdate
import GestoLinuxKit

/// Copies Gesto's GNOME Shell extension from the installation into the user's extension folder. It touches that one
/// folder (and a temporary one beside it), follows no link and enables nothing. The shell loads the copy at the next
/// login.
public struct GnomeExtensionInstaller: Sendable {
    public enum Failure: Error, Equatable {
        /// Neither XDG_DATA_HOME nor HOME is an absolute path.
        case noHomeFolder
        /// The installation holds no extension.
        case sourceMissing
        /// A link or a file where a folder of Gesto's copy or of the shell belongs.
        case notAFolder(path: String)
        /// The installation holds something that is neither a file nor a folder.
        case unexpectedEntry(path: String)
        case system(path: String, errorNumber: Int32)
    }

    private let source: String
    private let target: String?

    /// `source` is the extension of the installation, `target` the user's copy (`nil` without a home folder).
    public init(source: String, target: String?) {
        self.source = source
        self.target = target
    }

    /// The installation's data folder and the user's home.
    public init(environment: [String: String], executablePath: String) {
        self.init(
            source: LinuxPaths.dataDirectory(environment: environment, executablePath: executablePath)
                + "/gnome-extension",
            target: LinuxPaths.gnomeExtensionDirectory(environment: environment)
        )
    }

    /// Whether the user has a copy. A link in its place does not count.
    public var isInstalled: Bool {
        guard let target, Self.kind(of: target) == S_IFDIR else { return false }
        return Self.kind(of: target + "/metadata.json") == S_IFREG
    }

    /// The version of the user's copy; `nil` without a copy or for a source install, which has no version.
    public func installedVersion() -> String? {
        guard isInstalled, let target else { return nil }
        return Self.version(in: target)
    }

    /// Copies beside the target first and then exchanges the two, so a copy that fails leaves the old one.
    public func install() throws {
        let target = try checkedTarget()
        guard Self.kind(of: source + "/metadata.json") == S_IFREG else { throw Failure.sourceMissing }
        let extensions = (target as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: extensions, withIntermediateDirectories: true)

        var template = Array((extensions + "/." + LinuxPaths.gnomeExtensionUUID + ".XXXXXX").utf8CString)
        guard let made = mkdtemp(&template) else { throw Failure.system(path: extensions, errorNumber: errno) }
        let temporary = String(cString: made)
        // After the exchange this is the old copy.
        defer { try? FileManager.default.removeItem(atPath: temporary) }
        try Self.copyFolder(source, to: temporary)

        if Self.kind(of: target) == nil {
            guard rename(temporary, target) == 0 else { throw Failure.system(path: target, errorNumber: errno) }
        } else {
            let result = gesto_rename_exchange(temporary, target)
            guard result == 0 else { throw Failure.system(path: target, errorNumber: result) }
        }
    }

    /// Removes the user's copy; nothing to do without one.
    public func remove() throws {
        let target = try checkedTarget()
        guard Self.kind(of: target) != nil else { return }
        try FileManager.default.removeItem(atPath: target)
    }

    /// Installs again if there is a copy of another version. `true` if it did.
    @discardableResult
    public func renewIfOutdated() throws -> Bool {
        guard isInstalled, Self.kind(of: source + "/metadata.json") == S_IFREG,
              installedVersion() != Self.version(in: source) else { return false }
        try install()
        return true
    }

    /// The target, if neither it nor a folder of the shell above it is a link or a file.
    private func checkedTarget() throws -> String {
        guard let target else { throw Failure.noHomeFolder }
        let extensions = (target as NSString).deletingLastPathComponent
        let shell = (extensions as NSString).deletingLastPathComponent
        for path in [shell, extensions, target] {
            if let kind = Self.kind(of: path), kind != S_IFDIR { throw Failure.notAFolder(path: path) }
        }
        return target
    }

    /// The file type without following a link; `nil` if there is nothing.
    private static func kind(of path: String) -> mode_t? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return info.st_mode & S_IFMT
    }

    private static func version(in folder: String) -> String? {
        guard let data = FileManager.default.contents(atPath: folder + "/metadata.json"),
              let metadata = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return metadata["version-name"] as? String
    }

    /// Folders 0755 and files 0644, whatever the umask says.
    private static func copyFolder(_ source: String, to target: String) throws {
        guard chmod(target, 0o755) == 0 else { throw Failure.system(path: target, errorNumber: errno) }
        for name in try FileManager.default.contentsOfDirectory(atPath: source).sorted() {
            let from = source + "/" + name
            let to = target + "/" + name
            switch kind(of: from) {
            case S_IFDIR:
                guard mkdir(to, 0o755) == 0 else { throw Failure.system(path: to, errorNumber: errno) }
                try copyFolder(from, to: to)
            case S_IFREG:
                try Data(contentsOf: URL(fileURLWithPath: from)).write(to: URL(fileURLWithPath: to))
                guard chmod(to, 0o644) == 0 else { throw Failure.system(path: to, errorNumber: errno) }
            default:
                throw Failure.unexpectedEntry(path: from)
            }
        }
    }
}
#endif
