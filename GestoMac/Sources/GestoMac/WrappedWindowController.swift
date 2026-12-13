import AppKit
import SwiftUI

/// Shows the Wrapped in one window of 420×760 points (issue #217). A second `show` while the window is open
/// replaces its content instead of opening another window.
@MainActor
final class WrappedWindowController {
    private var window: NSWindow?

    func show(model: WrappedModel) {
        let title = WrappedPresentation.windowTitle(year: model.report.period.year)
        let content = NSHostingView(rootView: WrappedView(model: model))
        if let window {
            window.title = title
            window.contentView = content
        } else {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 760),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = title
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.moveToActiveSpace]
            window.contentView = content
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
