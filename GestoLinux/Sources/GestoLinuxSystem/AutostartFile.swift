#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit

/// The XDG autostart entry of the daemon (issue #172). The state is the file itself, like the macOS login
/// item: nothing is stored in the settings.
public struct AutostartFile: Sendable {
    public let path: String
    public let executablePath: String

    public init(path: String, executablePath: String) {
        self.path = path
        self.executablePath = executablePath
    }

    /// `true` if the file exists and starts this executable.
    public var isEnabled: Bool {
        guard let data = FileManager.default.contents(atPath: path) else { return false }
        return DesktopEntry.isGestoAutostart(String(decoding: data, as: UTF8.self), executablePath: executablePath)
    }

    /// Writes (atomically, 0644) or removes the entry. A foreign file at the path is never deleted.
    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        if !enabled {
            guard FileManager.default.fileExists(atPath: path) else { return true }
            guard isEnabled else { return false }
            return unlink(path) == 0
        }
        guard let entry = DesktopEntry.autostart(executablePath: executablePath) else { return false }
        let directory = (path as NSString).deletingLastPathComponent
        do {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try Data(entry.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
            _ = chmod(path, 0o644)
            return true
        } catch {
            return false
        }
    }
}
#endif
