import GestoCore

/// Receives search menu feedback from the event tap (issue #229). Implemented by the panel controller.
@MainActor
protocol SearchMenuPresenter: AnyObject {
    func present(_ feedback: SearchMenuFeedback)
}

/// Window side of the search menu. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol SearchMenuPanelSurface: AnyObject {
    /// Shows the block with one row per title, its top-left corner at `origin` (GesturePoint, y down).
    func show(titles: [String], at origin: GesturePoint)
    /// Highlights the row `row`, `nil` removes the highlight.
    func setHighlight(_ row: Int?)
    func hide()
}

/// Turns search menu feedback into surface calls. Holds no windows itself, so it is unit-tested with fakes.
/// Feedback that does not match the visible state is ignored, as in `AppMenuPanelController`.
@MainActor
final class SearchMenuPanelController: SearchMenuPresenter {
    private let surface: any SearchMenuPanelSurface
    private(set) var isVisible = false

    init(surface: any SearchMenuPanelSurface) {
        self.surface = surface
    }

    func present(_ feedback: SearchMenuFeedback) {
        switch feedback {
        case .none:
            break
        case .show(let titles, let origin):
            surface.show(titles: titles, at: origin)
            isVisible = true
        case .highlight(let row):
            guard isVisible else { return }
            surface.setHighlight(row)
        case .hide:
            guard isVisible else { return }
            isVisible = false
            surface.hide()
        }
    }
}
