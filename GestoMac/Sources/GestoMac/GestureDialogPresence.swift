import AppKit
import GestoCore

/// The drawing area of the gesture dialog, as far as the event tap has to know it.
@MainActor
protocol GestureDialogSurface: AnyObject {
    var isOnScreen: Bool { get }
    /// `true` if `screenPoint` (AppKit screen coordinates) lies in the area and its window is the topmost there.
    func isTopmost(at screenPoint: NSPoint) -> Bool
}

/// Answers the event tap whether a trigger press belongs to the gesture dialog. Asked per press, so there is no
/// state to reset: a closed or released dialog answers `false` by itself.
@MainActor
final class GestureDialogPresence {
    private weak var surface: (any GestureDialogSurface)?
    private let isAppActive: @MainActor () -> Bool
    private let primaryScreenHeight: @MainActor () -> CGFloat
    /// Called once per registration of a drawing area.
    var onAttach: (@MainActor () -> Void)?

    init(
        isAppActive: @escaping @MainActor () -> Bool = { NSApplication.shared.isActive },
        primaryScreenHeight: @escaping @MainActor () -> CGFloat = { NSScreen.screens.first?.frame.maxY ?? 0 }
    ) {
        self.isAppActive = isAppActive
        self.primaryScreenHeight = primaryScreenHeight
    }

    func attach(_ surface: any GestureDialogSurface) {
        guard self.surface !== surface else { return }
        self.surface = surface
        onAttach?()
    }

    /// Ignores a surface that is not the attached one.
    func detach(_ surface: any GestureDialogSurface) {
        guard self.surface === surface else { return }
        self.surface = nil
    }

    /// `point` is in the coordinates of the event tap: origin at the top left of the primary screen.
    func isFrontmost(at point: GesturePoint) -> Bool {
        guard let surface, surface.isOnScreen else { return false }
        // With Gesto active every press counts. Else the window server is asked, only while the area is visible.
        return isAppActive()
            || surface.isTopmost(at: NSPoint(x: point.x, y: primaryScreenHeight() - point.y))
    }
}
