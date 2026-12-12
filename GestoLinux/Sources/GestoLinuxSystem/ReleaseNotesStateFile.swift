#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// Stores the last release notes version the user has seen, in `~/.config/gesto/release-notes-seen` (issue #243).
/// The file holds one version and a newline, mode 0600, in a 0700 folder. Writes are atomic (temporary file, fsync,
/// rename), so a crash never leaves half a version behind.
public struct ReleaseNotesStateFile: ReleaseNotesSeenVersionStore, Sendable {
    public let path: String

    public init(path: String) {
        self.path = path
    }

    /// `nil` for a missing or unreadable file, a `v` prefix or any other text that is not a version.
    public func loadLastSeen() -> ReleaseVersion? {
        guard let data = FileManager.default.contents(atPath: path),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return LinuxPaths.releaseVersion(fileText: text)
    }

    @discardableResult
    public func saveLastSeen(_ version: ReleaseVersion) -> Bool {
        let directory = (path as NSString).deletingLastPathComponent
        guard LinuxSettingsFile.ensureDirectory(directory) else { return false }
        let temporary = path + ".tmp-\(getpid())"
        let descriptor = open(temporary, O_CREAT | O_TRUNC | O_WRONLY | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return false }
        let bytes = Array("\(version)\n".utf8)
        var offset = 0
        var written = true
        while offset < bytes.count {
            let count = bytes.withUnsafeBytes { buffer in
                write(descriptor, buffer.baseAddress! + offset, bytes.count - offset)
            }
            if count < 0 {
                if errno == EINTR { continue }
                written = false
                break
            }
            offset += count
        }
        let synced = written && fsync(descriptor) == 0
        _ = close(descriptor)
        guard synced, rename(temporary, path) == 0 else {
            _ = unlink(temporary)
            return false
        }
        return true
    }
}
#endif
