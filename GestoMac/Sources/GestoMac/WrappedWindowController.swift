import Foundation

/// Owns at most one Wrapped window (issue #217). Nothing exists while the window is closed. A second `show`
/// while it is open replaces the content of that window.
@MainActor
final class WrappedWindowController {
    /// `true` just before a window is shown, `false` after it closed. Keeps the app in the regular presence while open.
    var onWindowPresenceChange: (@MainActor (Bool) -> Void)?

    private let factory: any WrappedWindowFactory
    private var handle: (any WrappedWindowHandle)?

    init(factory: any WrappedWindowFactory) {
        self.factory = factory
    }

    /// True while a window exists.
    var isWindowOpen: Bool {
        handle != nil
    }

    func show(model: WrappedModel) {
        if let handle {
            handle.show(model: model)
            return
        }
        let newHandle = factory.makeWindow()
        // The identity check ignores a late close of an older window, so it cannot drop a newer one.
        newHandle.onClose = { [weak self, weak newHandle] in
            guard let self, let newHandle, self.handle === newHandle else { return }
            self.handle = nil
            self.onWindowPresenceChange?(false)
        }
        handle = newHandle
        onWindowPresenceChange?(true)
        newHandle.show(model: model)
    }
}
