import GestoCore

/// Release notes window fake: records the shown sections and counts closes; `close()` fires `onClose` once.
@MainActor
final class FakeReleaseNotesWindow: ReleaseNotesWindowHandle {
    var onClose: (@MainActor () -> Void)?
    private(set) var shownSections: [[ReleaseNotesSection]] = []
    private(set) var closeCount = 0

    func show(sections: [ReleaseNotesSection]) {
        shownSections.append(sections)
    }

    func close() {
        closeCount += 1
        let callback = onClose
        onClose = nil
        callback?()
    }

    /// What the user does with the close button: fires `onClose` like AppKit does.
    func closeByUser() {
        let callback = onClose
        onClose = nil
        callback?()
    }
}

/// Factory fake that remembers every window it made.
@MainActor
final class FakeReleaseNotesWindowFactory: ReleaseNotesWindowFactory {
    private(set) var windows: [FakeReleaseNotesWindow] = []

    var makeCount: Int {
        windows.count
    }

    func makeWindow() -> any ReleaseNotesWindowHandle {
        let window = FakeReleaseNotesWindow()
        windows.append(window)
        return window
    }
}
