import AppKit
import SwiftUI

/// The Wrapped window as the controller sees it. AppKit: `AppKitWrappedWindow`; tests use a fake.
@MainActor
protocol WrappedWindowHandle: AnyObject {
    /// Called once when the window closes. The controller then drops the handle.
    var onClose: (@MainActor () -> Void)? { get set }
    /// Shows the model and brings the window to the front. Replaces the content of an open window.
    func show(model: WrappedModel)
    /// Closes the window programmatically; fires `onClose` like a user close.
    func close()
}

/// Creates Wrapped windows. Called only when no window is open.
@MainActor
protocol WrappedWindowFactory {
    func makeWindow() -> any WrappedWindowHandle
}

/// Wrapped window. Handles ⌘W itself, because Gesto has no main menu with a "Close" item.
final class WrappedNSWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if SettingsWindow.isCloseShortcut(event) {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// AppKit implementation of `WrappedWindowHandle`. 420×760 points, titled and closable, not resizable.
@MainActor
final class AppKitWrappedWindow: NSObject, WrappedWindowHandle, NSWindowDelegate {
    let window: WrappedNSWindow
    private let hosting: NSHostingView<AnyView>
    var onClose: (@MainActor () -> Void)?

    override init() {
        // A placeholder: the real content is set in `show`, once a model exists.
        hosting = NSHostingView(rootView: AnyView(EmptyView()))
        let window = WrappedNSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 760),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        // ARC owns the window; `true` would release it a second time on close.
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.moveToActiveSpace)
        self.window = window
        super.init()
        window.delegate = self
        window.center()
    }

    func show(model: WrappedModel) {
        window.title = WrappedPresentation.windowTitle(year: model.report.period.year)
        hosting.rootView = AnyView(WrappedView(model: model))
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
}

/// Production factory: a new AppKit window for each call.
@MainActor
struct AppKitWrappedWindowFactory: WrappedWindowFactory {
    func makeWindow() -> any WrappedWindowHandle {
        AppKitWrappedWindow()
    }
}
