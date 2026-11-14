import GestoCore

/// Window side of the app menu. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol AppMenuPanelSurface: AnyObject {
    /// Shows the ring with `apps`, centered on `center` (GesturePoint coordinates, already clamped to the screen).
    func show(_ apps: MenuSlots<LauncherApp>, at center: GesturePoint)
    /// Draws the icon of `direction` larger, `nil` restores all icons.
    func setHighlight(_ direction: MenuDirection?)
    func hide()
}

/// Turns app menu feedback into surface calls. Holds no windows itself, so it is unit-tested with fakes.
@MainActor
final class AppMenuPanelController: AppMenuPresenter {
    private let surface: any AppMenuPanelSurface
    private(set) var isVisible = false

    init(surface: any AppMenuPanelSurface) {
        self.surface = surface
    }

    func present(_ feedback: AppMenuFeedback) {
        switch feedback {
        case .none:
            break
        case .show(let apps, let center):
            surface.show(apps, at: center)
            isVisible = true
        case .highlight(let direction):
            guard isVisible else { return }
            surface.setHighlight(direction)
        case .hide:
            guard isVisible else { return }
            isVisible = false
            surface.hide()
        }
    }
}
