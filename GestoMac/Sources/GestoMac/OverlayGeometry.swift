import CoreGraphics
import GestoCore

/// Pure coordinate and frame math for the feedback overlays. No windows, so it is unit-tested.
enum OverlayGeometry {
    /// GesturePoint (global, origin top-left of the primary screen, y down) to AppKit global
    /// coordinates (origin bottom-left of the primary screen, y up).
    static func appKitPoint(_ point: GesturePoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    /// Same point relative to a window whose AppKit frame is `frame`.
    static func localPoint(_ point: GesturePoint, primaryScreenHeight: CGFloat, in frame: CGRect) -> CGPoint {
        let global = appKitPoint(point, primaryScreenHeight: primaryScreenHeight)
        return CGPoint(x: global.x - frame.minX, y: global.y - frame.minY)
    }

    /// Index of the first frame containing `point`; otherwise the frame nearest to it.
    /// `nil` if `frames` is empty.
    static func indexOfScreen(containing point: CGPoint, in frames: [CGRect]) -> Int? {
        if let containing = frames.firstIndex(where: { $0.contains(point) }) {
            return containing
        }
        var best: (index: Int, distance: CGFloat)?
        for (index, frame) in frames.enumerated() {
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            let distance = dx * dx + dy * dy
            if best == nil || distance < best!.distance {
                best = (index, distance)
            }
        }
        return best?.index
    }

    /// HUD frame centered in `visibleFrame`, `bottomMargin` above its bottom edge. Width is
    /// clamped to the visible width; all values are rounded to whole points.
    static func hudFrame(contentSize: CGSize, in visibleFrame: CGRect, bottomMargin: CGFloat) -> CGRect {
        let width = min(contentSize.width, visibleFrame.width)
        return CGRect(
            x: visibleFrame.midX - width / 2,
            y: visibleFrame.minY + bottomMargin,
            width: width,
            height: contentSize.height
        ).integral
    }
}
