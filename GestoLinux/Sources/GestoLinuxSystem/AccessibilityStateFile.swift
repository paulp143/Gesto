#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit

/// The file `~/.config/gesto/accessibility-enabled-by-gesto` (issue #336): it exists exactly while Gesto has switched
/// the accessibility services on for the website list. It holds nothing; mode 0600 in a 0700 folder. A link or a
/// folder in its place is never followed or taken for the file.
public struct AccessibilityStateFile: AccessibilityStateStore, Sendable {
    public let path: String

    public init(path: String) {
        self.path = path
    }

    /// `true` for a regular file; a link or a folder does not count.
    public var exists: Bool {
        var status = stat()
        return lstat(path, &status) == 0 && status.st_mode & S_IFMT == S_IFREG
    }

    /// Makes the folder and the file; the file may exist already. `false` if something else is in its place.
    public func create() -> Bool {
        let directory = (path as NSString).deletingLastPathComponent
        guard LinuxSettingsFile.ensureDirectory(directory) else { return false }
        // No O_TRUNC and no following of a link: the file stays as it is, and a link in its place fails.
        let descriptor = open(path, O_CREAT | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return false }
        defer { _ = close(descriptor) }
        var status = stat()
        return fstat(descriptor, &status) == 0 && status.st_mode & S_IFMT == S_IFREG
    }

    /// `true` once the file is gone, also if it was not there.
    public func remove() -> Bool {
        if unlink(path) == 0 { return true }
        return errno == ENOENT
    }
}
#endif
