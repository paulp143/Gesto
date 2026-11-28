import AppKit
import SwiftUI
import os

/// Settings window. Handles ⌘W itself because Gesto has no main menu with a "Close" item (it is
/// a menu-bar app), so ⌘W from the keyboard or the "close tab" gesture (←→) would otherwise do nothing.
final class SettingsWindow: NSWindow {
    /// True for ⌘W without Shift, Option or Control. Caps Lock and other state flags are ignored.
    static func isCloseShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        return modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "w"
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if Self.isCloseShortcut(event) {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// AppKit implementation of `SettingsWindowHandle`. Owns the window; the window and its hosting
/// controller are freed when `SettingsWindowController` drops this handle on close.
@MainActor
final class AppKitSettingsWindow: NSObject, SettingsWindowHandle, NSWindowDelegate {
    static let title = "Gesto-Einstellungen"
    static let frameAutosaveName = "GestoSettingsWindow"
    private static let logger = Logger(subsystem: "com.gesto.app", category: "settings")

    let window: SettingsWindow
    var onClose: (@MainActor () -> Void)?

    /// The hosting controller of the settings window, configured like the app shows it. Tests use it so they
    /// exercise the same sizing and toolbar bridging as production (issue #136).
    static func makeHostingController(
        selection: SettingsTabSelection,
        dependencies: SettingsDependencies
    ) -> NSHostingController<SettingsView> {
        let hosting = NSHostingController(rootView: SettingsView(selection: selection, dependencies: dependencies))
        hosting.sizingOptions = [.preferredContentSize]
        // No toolbar: the sidebar of `SettingsView` replaced the tab switcher (issue #95).
        hosting.sceneBridgingOptions = []
        return hosting
    }

    init(selection: SettingsTabSelection, dependencies: SettingsDependencies) {
        let hosting = Self.makeHostingController(selection: selection, dependencies: dependencies)
        let window = SettingsWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.title = Self.title
        // The sidebar reaches under the transparent title bar; the title stays set
        // for VoiceOver and Mission Control.
        window.titleVisibility = .hidden
        // ARC owns the window; `true` would release it a second time on close.
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.level = .normal
        self.window = window
        super.init()
        window.delegate = self
        // The size is fixed before the window is centered. The hosting controller reports its preferred size
        // only after layout; centering a window that is still far taller than it ends up and then letting
        // it shrink around its bottom edge left the window at the bottom of the screen (issue #95).
        window.setContentSize(Self.contentSize)
        window.center()
        if !window.setFrameAutosaveName(Self.frameAutosaveName) {
            Self.logger.error("Frame autosave name already in use; window position is neither restored nor saved")
        }
        // A restored frame from an older layout may hang off the screen; it is replaced by a centered one.
        window.setContentSize(Self.contentSize)
        if !Self.isFullyVisible(window.frame, in: NSScreen.screens.map(\.visibleFrame)) {
            window.center()
        }
    }

    /// Fixed content size of the settings window.
    static var contentSize: NSSize {
        NSSize(width: SettingsView.windowWidth, height: SettingsView.windowHeight)
    }

    /// `true` if `frame` lies completely inside one of the screens' visible areas (menu bar and Dock excluded).
    /// Within one point, so rounding of saved frames does not count as off-screen.
    static func isFullyVisible(_ frame: NSRect, in visibleFrames: [NSRect]) -> Bool {
        visibleFrames.contains { $0.insetBy(dx: -1, dy: -1).contains(frame) }
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Keeps the window visible on top even if macOS declines the cooperative activation.
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        // Clear before calling: the callback drops the controller's reference, which frees
        // `self` and the window. AppKit keeps the window alive until `close` returns; the tests
        // `realCloseReleasesThroughController` and `commandWReleasesThroughController` cover this
        // path and pass under Address Sanitizer. Nothing touches `self` after the call.
        let callback = onClose
        onClose = nil
        callback?()
    }
}

/// Production factory. Holds the pane models (#49–#51); later issues add theirs to
/// `SettingsDependencies`.
@MainActor
struct AppKitSettingsWindowFactory: SettingsWindowFactory {
    let dependencies: SettingsDependencies

    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle {
        AppKitSettingsWindow(selection: selection, dependencies: dependencies)
    }
}
