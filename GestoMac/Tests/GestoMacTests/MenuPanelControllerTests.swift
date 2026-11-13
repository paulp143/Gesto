import GestoCore
import Testing

@MainActor
@Suite("Menu panel controller")
struct MenuPanelControllerTests {
    private let anchor = GesturePoint(x: 300, y: 200, timestamp: 0)

    private var root: MenuSlots<MenuSlot> {
        let submenu = MenuSubmenu(title: "Edit", entries: MenuSlots([.up: MenuEntry(action: .system(.toggleMute), title: nil)]))
        return MenuSlots([
            .up: .submenu(submenu),
            .right: .entry(MenuEntry(action: .bound(.builtIn(.redo)), title: "Redo")),
        ])
    }

    private func make() -> (MenuPanelController, RecordingMenuPanelSurface) {
        let surface = RecordingMenuPanelSurface()
        return (MenuPanelController(surface: surface), surface)
    }

    @Test func showDrawsTheContentThenClearsTheHighlight() {
        let (controller, surface) = make()
        controller.present(.show(.root(root), anchor: anchor))
        #expect(surface.calls == [
            .show(MenuPresentation.content(for: .root(root)), anchor),
            .setHighlight(nil),
        ])
        #expect(controller.isVisible)
    }

    @Test func highlightIsPassedOnForAnOccupiedSlot() {
        let (controller, surface) = make()
        controller.present(.show(.root(root), anchor: anchor))
        controller.present(.highlight(.right))
        #expect(surface.calls.last == .setHighlight(.right))
    }

    @Test func aGapIsNeverHighlighted() {
        let (controller, surface) = make()
        controller.present(.show(.root(root), anchor: anchor))
        controller.present(.highlight(.left))
        #expect(surface.calls.last == .setHighlight(nil))
    }

    @Test func removingTheHighlightIsPassedOn() {
        let (controller, surface) = make()
        controller.present(.show(.root(root), anchor: anchor))
        controller.present(.highlight(nil))
        #expect(surface.calls.last == .setHighlight(nil))
    }

    @Test func highlightWhileHiddenMakesNoCall() {
        let (controller, surface) = make()
        controller.present(.highlight(.up))
        #expect(surface.calls.isEmpty)
    }

    @Test func hideWhileHiddenMakesNoCall() {
        let (controller, surface) = make()
        controller.present(.hide)
        #expect(surface.calls.isEmpty)
        #expect(!controller.isVisible)
    }

    @Test func hideHidesOnceAndForgetsTheContent() {
        let (controller, surface) = make()
        controller.present(.show(.root(root), anchor: anchor))
        controller.present(.hide)
        controller.present(.hide)
        #expect(surface.calls.filter { $0 == .hide }.count == 1)
        #expect(!controller.isVisible)
        controller.present(.highlight(.right))
        #expect(surface.calls.last == .hide)
    }

    @Test func noneMakesNoCall() {
        let (controller, surface) = make()
        controller.present(.none)
        #expect(surface.calls.isEmpty)
    }

    @Test func aSubmenuShowReplacesTheContent() {
        let (controller, surface) = make()
        controller.present(.show(.root(root), anchor: anchor))
        guard case .submenu(let submenu)? = root[.up] else {
            Issue.record("up must be a submenu")
            return
        }
        controller.present(.show(.submenu(submenu), anchor: anchor))
        #expect(surface.calls.suffix(2) == [
            .show(MenuPresentation.content(for: .submenu(submenu)), anchor),
            .setHighlight(nil),
        ])
        // Inside the submenu only `up` is occupied.
        controller.present(.highlight(.right))
        #expect(surface.calls.last == .setHighlight(nil))
        controller.present(.highlight(.up))
        #expect(surface.calls.last == .setHighlight(.up))
    }
}
