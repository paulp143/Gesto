import GestoCore
import Testing

@MainActor
@Suite("Release notes window controller (issue #242)")
struct ReleaseNotesControllerTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    private func notes() -> ReleaseNotes {
        ReleaseNotes(sections: [
            ReleaseNotesSection(version: version("0.1.2"), groups: [ReleaseNotesGroup(kind: .new, items: ["Neu"])]),
            ReleaseNotesSection(version: version("0.0.5"), groups: [ReleaseNotesGroup(kind: .fixed, items: ["Alt"])]),
        ])
    }

    /// Controller with a factory and a presence recorder.
    private func makeController(notes: ReleaseNotes?) -> (ReleaseNotesController, FakeReleaseNotesWindowFactory, PresenceLog) {
        let factory = FakeReleaseNotesWindowFactory()
        let controller = ReleaseNotesController(factory: factory, loadNotes: { notes })
        let log = PresenceLog()
        controller.onWindowPresenceChange = { log.values.append($0) }
        return (controller, factory, log)
    }

    @Test("A selection with matches opens one window and reports presence")
    func showAfterLaunchOpens() {
        let (controller, factory, log) = makeController(notes: notes())
        controller.showAfterLaunch(.newer(than: version("0.0.5"), upTo: version("0.1.2")))
        #expect(factory.makeCount == 1)
        #expect(factory.windows.first?.shownSections.last?.map(\.version.description) == ["0.1.2"])
        #expect(log.values == [true])
        #expect(controller.isWindowOpen)
    }

    @Test("A selection without matches opens nothing")
    func emptySelectionOpensNothing() {
        let (controller, factory, log) = makeController(notes: notes())
        controller.showAfterLaunch(.only(version("0.2.0")))
        #expect(factory.makeCount == 0)
        #expect(log.values.isEmpty)
        #expect(!controller.isWindowOpen)
    }

    @Test("Missing notes open nothing after launch")
    func missingNotesOpenNothing() {
        let (controller, factory, log) = makeController(notes: nil)
        controller.showAfterLaunch(.all)
        #expect(factory.makeCount == 0)
        #expect(log.values.isEmpty)
    }

    @Test("Show all while open replaces the content and keeps one window")
    func showAllReplacesContent() {
        let (controller, factory, _) = makeController(notes: notes())
        controller.showAfterLaunch(.only(version("0.1.2")))
        controller.showAll()
        #expect(factory.makeCount == 1)
        #expect(factory.windows.first?.shownSections.last?.map(\.version.description) == ["0.1.2", "0.0.5"])
    }

    @Test("Show all without notes opens a window with no sections")
    func showAllWithoutNotes() {
        let (controller, factory, log) = makeController(notes: nil)
        controller.showAll()
        #expect(factory.makeCount == 1)
        #expect(factory.windows.first?.shownSections.last == [])
        #expect(log.values == [true])
    }

    @Test("The user closing the window clears it and reports presence off")
    func userCloseClears() {
        let (controller, factory, log) = makeController(notes: notes())
        controller.showAll()
        factory.windows.first?.closeByUser()
        #expect(!controller.isWindowOpen)
        #expect(log.values == [true, false])
    }

    @Test("Showing again after the user closed the window opens a new one")
    func reopensAfterClose() {
        let (controller, factory, log) = makeController(notes: notes())
        controller.showAll()
        factory.windows[0].closeByUser()
        controller.showAll()
        #expect(factory.makeCount == 2)
        #expect(log.values == [true, false, true])
        #expect(controller.isWindowOpen)
    }

    @Test("A launch selection while a window is open replaces its content")
    func showAfterLaunchWhileOpen() {
        let (controller, factory, _) = makeController(notes: notes())
        controller.showAll()
        controller.showAfterLaunch(.only(version("0.1.2")))
        #expect(factory.makeCount == 1)
        #expect(factory.windows.first?.shownSections.last?.map(\.version.description) == ["0.1.2"])
    }

    @Test("A late close of an older window is ignored")
    func lateCloseIgnored() {
        let (controller, factory, log) = makeController(notes: notes())
        controller.showAll()
        let old = factory.windows[0]
        old.closeByUser()
        controller.showAll()
        #expect(factory.makeCount == 2)
        old.closeByUser()
        #expect(controller.isWindowOpen)
        #expect(log.values == [true, false, true])
    }
}

/// Records every presence change in order.
@MainActor
final class PresenceLog {
    var values: [Bool] = []
}
