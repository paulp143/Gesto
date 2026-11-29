#if os(Linux)
import Glibc
import GestoCore
import GestoLinuxKit

/// The daemon's view of the settings file (issue #172). Watches the directory with inotify (the file is
/// replaced by rename, so its inode changes) and reports only actual changes; the echo of its own writes
/// compares equal and is ignored. Invalid files are ignored, the previous settings stay.
@MainActor
public final class SettingsSync {
    public private(set) var settings: GestoSettings
    private let file: LinuxSettingsFile
    private let log: @Sendable (String) -> Void
    private let onChange: @MainActor (GestoSettings) -> Void
    private var inotify: MainQueueInotify?
    private var reportedInvalid = false

    public init(file: LinuxSettingsFile, log: @escaping @Sendable (String) -> Void, onChange: @escaping @MainActor (GestoSettings) -> Void) {
        self.file = file
        self.log = log
        self.onChange = onChange
        settings = LinuxSettingsFile.decodeIfValid(file.load()) ?? .default
    }

    /// Creates the directory if needed and starts watching it. Idempotent.
    public func start() {
        guard inotify == nil else { return }
        guard LinuxSettingsFile.ensureDirectory(file.directory) else {
            log("cannot create \(file.directory); settings changes from the settings window are not seen")
            return
        }
        inotify = MainQueueInotify(watches: [(file.directory, UInt32(IN_MOVED_TO | IN_CLOSE_WRITE))]) { [weak self] events in
            guard let self else { return }
            let relevant = events.contains { $0.name == "settings.json" || $0.mask & UInt32(IN_Q_OVERFLOW) != 0 }
            if relevant { self.reload() }
        }
    }

    public func stop() {
        inotify?.stop()
        inotify = nil
    }

    /// Writes a change (read-modify-write under the file lock) and applies it at once.
    public func update(_ change: (inout GestoSettings) -> Void) {
        guard let written = file.update(change) else {
            log("cannot write \(file.path)")
            return
        }
        apply(written)
    }

    private func reload() {
        guard let loaded = LinuxSettingsFile.decodeIfValid(file.load()) else {
            if !reportedInvalid {
                reportedInvalid = true
                log("settings.json is invalid; keeping the previous settings")
            }
            return
        }
        reportedInvalid = false
        apply(loaded)
    }

    private func apply(_ next: GestoSettings) {
        guard next != settings else { return }
        settings = next
        onChange(next)
    }
}
#endif
