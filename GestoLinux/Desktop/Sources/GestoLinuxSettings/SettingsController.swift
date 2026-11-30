#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxSystem

/// The settings window's view of the settings file (issue #172): reads it, writes changes through the
/// file lock, and tells the panes when the file changed behind its back (the daemon's tray pauses
/// gestures, for example). Not isolated to any actor: it runs on the GTK main thread only.
final class SettingsController {
    let directory: String
    let file: LinuxSettingsFile
    private(set) var settings: GestoSettings
    private var handlers: [(GestoSettings) -> Void] = []
    private var listener: InotifyListener?

    init(directory: String) {
        self.directory = directory
        file = LinuxSettingsFile(directory: directory)
        settings = LinuxSettingsFile.decodeIfValid(file.load()) ?? .default
        _ = LinuxSettingsFile.ensureDirectory(directory)
        listener = InotifyListener(watches: [(directory, UInt32(IN_MOVED_TO | IN_CLOSE_WRITE))]) { [unowned self] events in
            let relevant = events.contains { $0.name == "settings.json" || $0.mask & UInt32(IN_Q_OVERFLOW) != 0 }
            if relevant { self.reload() }
        }
    }

    /// Called with the new settings after every change, whoever made it. Panes set their widgets from it.
    func onChange(_ handler: @escaping (GestoSettings) -> Void) {
        handlers.append(handler)
    }

    /// Writes a change (read-modify-write under the file lock). `false` if the file could not be written.
    @discardableResult
    func change(_ body: (inout GestoSettings) -> Void) -> Bool {
        guard let written = file.update(body) else { return false }
        apply(written)
        return true
    }

    private func reload() {
        // A file that does not parse is ignored: the previous settings stay on screen.
        guard let loaded = LinuxSettingsFile.decodeIfValid(file.load()) else { return }
        apply(loaded)
    }

    private func apply(_ next: GestoSettings) {
        guard next != settings else { return }
        settings = next
        for handler in handlers { handler(next) }
    }
}
#endif
