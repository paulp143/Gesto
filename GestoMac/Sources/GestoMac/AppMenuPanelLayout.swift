import CoreGraphics
import GestoCore

/// Pure layout of the app menu panel. The ring geometry comes from `AppMenuRing`, the same type
/// the tracker hit-tests with, so the drawn icons are exactly the clickable ones.
enum AppMenuPanelLayout {
    static let ring = AppMenuRing.standard

    /// The panel is a square that holds the whole ring.
    static var panelSize: CGSize {
        CGSize(width: ring.diameter, height: ring.diameter)
    }

    /// Frame of the icon for `direction` inside the panel, in AppKit view coordinates (origin
    /// bottom-left, y up). The ring offsets use y down, so the vertical sign flips.
    /// With `highlighted`, the frame is `AppMenuRing.highlightScale` times larger around the same centre.
    static func iconFrame(for direction: MenuDirection, highlighted: Bool = false) -> CGRect {
        let offset = ring.iconCenterOffset(for: direction)
        let side = ring.diameter
        let size = highlighted ? ring.iconSize * AppMenuRing.highlightScale : ring.iconSize
        return CGRect(
            x: side / 2 + offset.dx - size / 2,
            y: side / 2 - offset.dy - size / 2,
            width: size,
            height: size
        )
    }
}
