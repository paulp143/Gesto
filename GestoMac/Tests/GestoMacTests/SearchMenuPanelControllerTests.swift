import GestoCore
import Testing

/// Records the calls the controller makes on its surface.
@MainActor
private final class RecordingSearchMenuSurface: SearchMenuPanelSurface {
    enum Call: Equatable {
        case show([String], GesturePoint)
        case highlight(Int?)
        case hide
    }

    private(set) var calls: [Call] = []

    func show(titles: [String], at origin: GesturePoint) {
        calls.append(.show(titles, origin))
    }

    func setHighlight(_ row: Int?) {
        calls.append(.highlight(row))
    }

    func hide() {
        calls.append(.hide)
    }
}

@MainActor
@Suite("Search menu panel controller")
struct SearchMenuPanelControllerTests {
    private let origin = GesturePoint(x: 10, y: 20, timestamp: 0)

    @Test func noneDoesNothing() {
        let surface = RecordingSearchMenuSurface()
        let controller = SearchMenuPanelController(surface: surface)
        controller.present(.none)
        #expect(surface.calls.isEmpty)
        #expect(!controller.isVisible)
    }

    @Test func showThenHighlightThenHide() {
        let surface = RecordingSearchMenuSurface()
        let controller = SearchMenuPanelController(surface: surface)
        controller.present(.show(titles: ["Google", "Finder"], origin: origin))
        #expect(controller.isVisible)
        controller.present(.highlight(1))
        controller.present(.hide)
        #expect(!controller.isVisible)
        #expect(surface.calls == [
            .show(["Google", "Finder"], origin),
            .highlight(1),
            .hide,
        ])
    }

    @Test func highlightAndHideWhileHiddenAreIgnored() {
        let surface = RecordingSearchMenuSurface()
        let controller = SearchMenuPanelController(surface: surface)
        controller.present(.highlight(0))
        controller.present(.hide)
        #expect(surface.calls.isEmpty)
    }

    @Test func hideWhileVisibleHidesOnce() {
        let surface = RecordingSearchMenuSurface()
        let controller = SearchMenuPanelController(surface: surface)
        controller.present(.show(titles: ["A"], origin: origin))
        controller.present(.hide)
        controller.present(.hide)
        #expect(surface.calls.filter { $0 == .hide }.count == 1)
    }

    @Test func highlightNilClearsTheRow() {
        let surface = RecordingSearchMenuSurface()
        let controller = SearchMenuPanelController(surface: surface)
        controller.present(.show(titles: ["A", "B"], origin: origin))
        controller.present(.highlight(nil))
        #expect(surface.calls.last == .highlight(nil))
    }
}
