import AppKit
import SwiftUI

/// Tutorial window. Handles ⌘W itself like the settings window, because Gesto has no main menu
/// with a "Close" item.
final class TutorialWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if SettingsWindow.isCloseShortcut(event) {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// AppKit implementation of `TutorialWindowHandle`. The window and its hosting controller are
/// freed when `TutorialController` drops this handle on close.
@MainActor
final class AppKitTutorialWindow: NSObject, TutorialWindowHandle, NSWindowDelegate {
    let window: TutorialWindow
    var onClose: (@MainActor () -> Void)?
    var onKeyChange: (@MainActor (Bool) -> Void)?

    init(model: TutorialModel) {
        let hosting = NSHostingController(rootView: TutorialView(model: model))
        // No content-driven sizing: the window keeps the fixed size of `TutorialView`.
        hosting.sizingOptions = []
        let window = TutorialWindow(contentViewController: hosting)
        window.setContentSize(NSSize(width: TutorialView.width, height: TutorialView.height))
        window.styleMask = [.titled, .closable]
        // The title stays for VoiceOver and Mission Control; the title bar itself is not drawn,
        // so the window reads as one surface like a macOS welcome window.
        window.title = TutorialPresentation.windowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        // ARC owns the window; `true` would release it a second time on close.
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.level = .normal
        self.window = window
        super.init()
        window.delegate = self
        window.center()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Keeps the window visible on top even if macOS declines the cooperative activation.
        window.orderFrontRegardless()
    }

    func close() {
        window.close()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        onKeyChange?(true)
    }

    func windowDidResignKey(_ notification: Notification) {
        onKeyChange?(false)
    }

    func windowWillClose(_ notification: Notification) {
        // Cleared before the callback: it drops the controller's reference, which frees `self`.
        onKeyChange = nil
        let callback = onClose
        onClose = nil
        callback?()
    }
}

/// Production factory.
@MainActor
struct AppKitTutorialWindowFactory: TutorialWindowFactory {
    func makeWindow(model: TutorialModel) -> any TutorialWindowHandle {
        AppKitTutorialWindow(model: model)
    }
}
