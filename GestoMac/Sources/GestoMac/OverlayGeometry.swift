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

    /// Frame of `size` centered on `point`, shifted to lie inside `visibleFrame`. If it is larger
    /// than `visibleFrame` in a dimension, it is pinned to that dimension's lower edge. The origin
    /// is rounded to whole points.
    static func menuFrame(size: CGSize, centeredAt point: CGPoint, in visibleFrame: CGRect) -> CGRect {
        func origin(_ center: CGFloat, length: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
            guard length <= upper - lower else { return lower }
            return min(max((center - length / 2).rounded(), lower), upper - length)
        }
        return CGRect(
            x: origin(point.x, length: size.width, lower: visibleFrame.minX, upper: visibleFrame.maxX),
            y: origin(point.y, length: size.height, lower: visibleFrame.minY, upper: visibleFrame.maxY),
            width: size.width,
            height: size.height
        ).integral
    }

    /// Centre of a menu of `size` placed at `anchor`, shifted so the whole menu lies inside the
    /// visible frame of the anchor's screen, in `GesturePoint` coordinates (y down). The
    /// result keeps the anchor's timestamp. Hit-testing must use this centre, not the anchor, so
    /// the drawn ring and the clickable ring are the same. Returns `anchor` if there are no screens.
    /// `screenFrames` and `visibleFrames` are index-aligned (like `NSScreen.screens`).
    static func menuCenter(
        for anchor: GesturePoint,
        size: CGSize,
        primaryScreenHeight: CGFloat,
        screenFrames: [CGRect],
        visibleFrames: [CGRect]
    ) -> GesturePoint {
        let global = appKitPoint(anchor, primaryScreenHeight: primaryScreenHeight)
        // The screen is chosen in the anchor's own top-left coordinates. `CGRect.contains` is
        // half-open, so choosing in the flipped AppKit space would give a pointer on the first
        // pixel row of a screen to the screen above it.
        let topLeftFrames = screenFrames.map {
            CGRect(x: $0.minX, y: primaryScreenHeight - $0.maxY, width: $0.width, height: $0.height)
        }
        let point = CGPoint(x: anchor.x, y: anchor.y)
        guard let index = indexOfScreen(containing: point, in: topLeftFrames), index < visibleFrames.count else {
            return anchor
        }
        let frame = menuFrame(size: size, centeredAt: global, in: visibleFrames[index])
        return GesturePoint(
            x: Double(frame.midX),
            y: Double(primaryScreenHeight - frame.midY),
            timestamp: anchor.timestamp
        )
    }
}
