import GestoCore

/// One release notes window as the controller sees it. AppKit: `AppKitReleaseNotesWindow`; tests use a fake.
@MainActor
protocol ReleaseNotesWindowHandle: AnyObject {
    /// Called once when the window closes. The controller then drops the handle.
    var onClose: (@MainActor () -> Void)? { get set }
    /// Shows the given sections and brings the window to the front. Replaces the content of an open window.
    func show(sections: [ReleaseNotesSection])
    /// Closes the window programmatically; fires `onClose` like a user close.
    func close()
}

/// Creates release notes windows. Called only when no window is open.
@MainActor
protocol ReleaseNotesWindowFactory {
    func makeWindow() -> any ReleaseNotesWindowHandle
}

/// Owns at most one release notes window (issue #242). Nothing exists while the window is closed, and the
/// notes file is read only when a window is about to be shown.
@MainActor
final class ReleaseNotesController {
    /// `true` just before a window is shown, `false` after it closed. Keeps the app in the regular presence while open.
    var onWindowPresenceChange: (@MainActor (Bool) -> Void)?

    private let factory: any ReleaseNotesWindowFactory
    private let loadNotes: @MainActor () -> ReleaseNotes?
    private var handle: (any ReleaseNotesWindowHandle)?

    init(
        factory: any ReleaseNotesWindowFactory,
        loadNotes: @escaping @MainActor () -> ReleaseNotes?
    ) {
        self.factory = factory
        self.loadNotes = loadNotes
    }

    /// True while a window exists.
    var isWindowOpen: Bool {
        handle != nil
    }

    /// After an update: shows the selection, but opens no window if the notes are missing or nothing matches.
    func showAfterLaunch(_ selection: ReleaseNotesSelection) {
        guard let notes = loadNotes() else { return }
        let sections = notes.sections(for: selection)
        guard !sections.isEmpty else { return }
        present(sections)
    }

    /// Settings › About › "Neuerungen": always opens, with the whole history. Missing notes show the empty text.
    func showAll() {
        present(loadNotes()?.sections(for: .all) ?? [])
    }

    private func present(_ sections: [ReleaseNotesSection]) {
        if let handle {
            handle.show(sections: sections)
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
        newHandle.show(sections: sections)
    }
}
