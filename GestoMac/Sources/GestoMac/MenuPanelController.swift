import GestoCore

/// Window side of the app menu. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol MenuPanelSurface: AnyObject {
    /// Shows `content`, centered on `anchor` (GesturePoint coordinates), with no highlight.
    func show(_ content: MenuPanelContent, at anchor: GesturePoint)
    /// Highlights one direction's cell, `nil` removes the highlight.
    func setHighlight(_ direction: MenuDirection?)
    func hide()
}

/// Turns menu feedback into surface calls. Holds no windows itself, so it is unit-tested with fakes.
@MainActor
final class MenuPanelController: MenuPresenter {
    private let surface: any MenuPanelSurface
    /// Cells of the page on screen. A gap is never highlighted.
    private var content: MenuPanelContent?
    private(set) var isVisible = false

    init(surface: any MenuPanelSurface) {
        self.surface = surface
    }

    func present(_ feedback: MenuFeedback) {
        switch feedback {
        case .none:
            break
        case .show(let screen, let anchor):
            let content = MenuPresentation.content(for: screen)
            self.content = content
            surface.show(content, at: anchor)
            surface.setHighlight(nil)
            isVisible = true
        case .highlight(let direction):
            guard isVisible else { return }
            if let direction, content?.cells[direction.slotIndex].isEmpty == false {
                surface.setHighlight(direction)
            } else {
                surface.setHighlight(nil)
            }
        case .hide:
            guard isVisible else { return }
            isVisible = false
            content = nil
            surface.hide()
        }
    }
}
