#if os(Linux)
import Foundation
import Glibc
import GestoCore

/// The settings file shared by the daemon and the settings window (issue #172):
/// `<directory>/settings.json` with the bytes of `GestoSettings.encodedData()`.
///
/// Every write is atomic (temporary file, fsync, rename) and runs under `flock` on `settings.lock`, so the
/// two processes never lose each other's changes and a reader never sees half a file. Nonisolated value
/// type: the GTK settings process uses it without Swift concurrency.
public struct LinuxSettingsFile: Sendable {
    public let directory: String

    public init(directory: String) {
        self.directory = directory
    }

    public var path: String { directory + "/settings.json" }
    private var lockPath: String { directory + "/settings.lock" }

    public func load() -> Data? {
        FileManager.default.contents(atPath: path)
    }

    /// Replaces the file. `false` on any I/O failure (nothing half-written stays behind).
    @discardableResult
    public func save(_ data: Data) -> Bool {
        withLock { writeLocked(data) } ?? false
    }

    /// Read-modify-write under the lock. Returns the written settings, `nil` on I/O failure.
    ///
    /// A file that exists but cannot be read (a typo from editing by hand) is not overwritten silently: the
    /// daemon and the window ignore it, so the change would otherwise replace the user's bindings with the
    /// defaults. It is renamed to `settings.json.invalid` first (a former backup of that name is replaced).
    public func update(_ change: (inout GestoSettings) -> Void) -> GestoSettings? {
        withLock { () -> GestoSettings? in
            let existing = load()
            if existing != nil, Self.decodeIfValid(existing) == nil {
                guard rename(path, path + ".invalid") == 0 else { return nil }
            }
            var settings = Self.decodeIfValid(existing) ?? .default
            change(&settings)
            guard let data = try? settings.encodedData(), writeLocked(data) else { return nil }
            return settings
        } ?? nil
    }

    /// `nil` for missing data or data that is not a JSON object. `GestoSettings.decoded(from:)` would
    /// turn garbage into `.default`, which must not replace the user's settings.
    public static func decodeIfValid(_ data: Data?) -> GestoSettings? {
        guard let data, (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
        return GestoSettings.decoded(from: data)
    }

    /// Creates `path` with missing parents (0700, as XDG prescribes for a missing base directory).
    /// `true` if the directory exists afterwards.
    public static func ensureDirectory(_ path: String) -> Bool {
        do {
            try FileManager.default.createDirectory(
                atPath: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
            return true
        } catch {
            return false
        }
    }

    /// Creates the directory (0700), takes the exclusive lock and runs `body`. `nil` if the lock failed.
    private func withLock<T>(_ body: () -> T) -> T? {
        guard Self.ensureDirectory(directory) else { return nil }
        let lock = open(lockPath, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard lock >= 0 else { return nil }
        defer { _ = close(lock) }
        guard flock(lock, LOCK_EX) == 0 else { return nil }
        defer { _ = flock(lock, LOCK_UN) }
        return body()
    }

    /// Temporary file (0600), full write, fsync, rename. Call with the lock held.
    private func writeLocked(_ data: Data) -> Bool {
        let temporary = path + ".tmp-\(getpid())"
        let descriptor = open(temporary, O_CREAT | O_TRUNC | O_WRONLY | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return false }
        let written = data.withUnsafeBytes { buffer -> Bool in
            var offset = 0
            while offset < buffer.count {
                let count = write(descriptor, buffer.baseAddress! + offset, buffer.count - offset)
                if count < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                offset += count
            }
            return true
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
