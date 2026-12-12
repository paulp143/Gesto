import AppKit
import GestoCore
import SwiftUI

/// Release notes window. Handles ⌘W itself, because Gesto has no main menu with a "Close" item.
final class ReleaseNotesNSWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if SettingsWindow.isCloseShortcut(event) {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// AppKit implementation of `ReleaseNotesWindowHandle`. The controller drops the handle on close, which frees the window.
@MainActor
final class AppKitReleaseNotesWindow: NSObject, ReleaseNotesWindowHandle, NSWindowDelegate {
    let window: ReleaseNotesNSWindow
    private let hosting: NSHostingView<ReleaseNotesView>
    var onClose: (@MainActor () -> Void)?

    override init() {
        // A placeholder view: `self` can only be captured after `super.init`, so the real view is set below.
        hosting = NSHostingView(rootView: ReleaseNotesView(sections: [], close: {}))
        let window = ReleaseNotesNSWindow(
            contentRect: NSRect(x: 0, y: 0, width: ReleaseNotesView.width, height: ReleaseNotesView.height),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = ReleaseNotesPresentation.windowTitle
        window.contentView = hosting
        window.minSize = NSSize(width: ReleaseNotesView.minimumWidth, height: ReleaseNotesView.minimumHeight)
        // ARC owns the window; `true` would release it a second time on close.
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.moveToActiveSpace)
        self.window = window
        super.init()
        window.delegate = self
        hosting.rootView = makeView(sections: [])
        window.center()
    }

    func show(sections: [ReleaseNotesSection]) {
        hosting.rootView = makeView(sections: sections)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Keeps the window visible on top even if macOS declines the cooperative activation.
        window.orderFrontRegardless()
    }

    func close() {
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        // Cleared before the callback: it drops the controller's reference, which frees `self`.
        let callback = onClose
        onClose = nil
        callback?()
    }

    private func makeView(sections: [ReleaseNotesSection]) -> ReleaseNotesView {
        ReleaseNotesView(sections: sections, close: { [weak self] in self?.close() })
    }
}

/// Production factory: a new AppKit window for each call.
@MainActor
struct AppKitReleaseNotesWindowFactory: ReleaseNotesWindowFactory {
    func makeWindow() -> any ReleaseNotesWindowHandle {
        AppKitReleaseNotesWindow()
    }
}
