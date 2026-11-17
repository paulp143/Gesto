import Foundation
import GestoCore

/// Window side of the help bar. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol HelpBarSurface: AnyObject {
    /// Shows `lines` (1...HelpBarController.maximumEntries) at the bottom of the screen with the pointer.
    func show(_ lines: [String])
    func hide()
}

/// Watches left and other mouse-button downs anywhere, without swallowing them. Exists only while started.
@MainActor
protocol MouseDownMonitor: AnyObject {
    /// Starts watching. `onMouseDown` runs on the main actor for every left/other down and when
    /// macOS disables the tap. Already started: only the handler is replaced. `false` if the tap
    /// could not be created.
    @discardableResult
    func start(_ onMouseDown: @escaping @MainActor () -> Void) -> Bool
    /// Stops watching. Safe inside the callback (removal is deferred). Idempotent.
    func stop()
}

/// Help bar at the bottom of the screen (issue #28): shows lines, hides after `displayDuration`
/// or on any left/other click. Owns no windows; no timer and no tap while hidden.
@MainActor
final class HelpBarController {
    static let maximumEntries = 12
    /// Applied on the next `show`; a visible bar keeps its timer.
    var displayDuration: Duration = .seconds(GestoSettings.defaultHelpBarDurationSeconds)
    private(set) var isVisible = false

    private let surface: any HelpBarSurface
    private let timer: any OneShotTimer
    private let mouseDownMonitor: any MouseDownMonitor

    init(surface: any HelpBarSurface, timer: any OneShotTimer, mouseDownMonitor: any MouseDownMonitor) {
        self.surface = surface
        self.timer = timer
        self.mouseDownMonitor = mouseDownMonitor
    }

    /// Empty `lines` hides. Otherwise shows the first `maximumEntries`, (re)starts the timer with
    /// `displayDuration` and starts the monitor if the bar was hidden.
    func show(_ lines: [String]) {
        guard !lines.isEmpty else {
            hide()
            return
        }
        surface.show(Array(lines.prefix(Self.maximumEntries)))
        if !isVisible {
            isVisible = true
            mouseDownMonitor.start { [weak self] in
                self?.hide()
            }
        }
        timer.schedule(after: displayDuration) { [weak self] in
            self?.hide()
        }
    }

    /// No-op while hidden. Cancels the timer, stops the monitor, hides the surface.
    func hide() {
        guard isVisible else { return }
        isVisible = false
        timer.cancel()
        mouseDownMonitor.stop()
        surface.hide()
    }
}
