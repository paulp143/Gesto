import CoreGraphics
import GestoCore

/// Panel-local frames (AppKit, y up) of the bottom HUD: the title on top and the hint lines
/// below it (issue #27). All values are whole points.
struct HUDLayout: Equatable {
    let contentSize: CGSize
    let titleFrame: CGRect
    /// One frame per hint size, top to bottom.
    let hintFrames: [CGRect]
}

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
    /// clamped to the visible width; all values are rounded to whole points. Delegates to
    /// `overlayFrame` (issue #177).
    static func hudFrame(contentSize: CGSize, in visibleFrame: CGRect, bottomMargin: CGFloat) -> CGRect {
        overlayFrame(
            contentSize: contentSize,
            position: .bottomCenter,
            pointer: nil,
            in: visibleFrame,
            margin: bottomMargin
        )
    }

    /// Frame of an overlay of `contentSize` on `visibleFrame` (AppKit coordinates, y up) for `position`
    /// (issue #177). `pointer` is in AppKit screen coordinates; `nil` falls back to bottom center.
    /// Width is clamped to the visible width and the result is rounded to whole points. The placement
    /// itself is `OverlayPlacement`, shared with Linux; this only converts between y-up and y-down.
    static func overlayFrame(
        contentSize: CGSize,
        position: OverlayPosition,
        pointer: CGPoint?,
        in visibleFrame: CGRect,
        margin: CGFloat = OverlayPlacement.margin
    ) -> CGRect {
        let width = min(contentSize.width, visibleFrame.width)
        let height = contentSize.height
        let local = OverlayRect(x: 0, y: 0, width: visibleFrame.width, height: visibleFrame.height)
        let localPointer = pointer.map {
            OverlayPoint(x: $0.x - visibleFrame.minX, y: visibleFrame.maxY - $0.y)
        }
        let origin = OverlayPlacement.origin(
            for: position,
            width: width,
            height: height,
            pointer: localPointer,
            in: local,
            margin: margin
        )
        return CGRect(
            x: visibleFrame.minX + origin.x,
            y: visibleFrame.maxY - origin.y - height,
            width: width,
            height: height
        ).integral
    }

    /// Layout of the HUD content. Label sizes and paddings are rounded up, `maximumWidth` down.
    /// Width: the widest label plus `2 * paddingX`, at least `minimumWidth`, at most
    /// `maximumWidth`. Labels wider than the inner width are clamped (they truncate). The title
    /// is centered at the top; the hints follow below, `hintSpacing` apart, sharing one left edge
    /// so their monospaced arrows line up, the block centered but never left of `paddingX`.
    static func hudLayout(
        titleSize: CGSize,
        hintSizes: [CGSize],
        paddingX: CGFloat,
        paddingY: CGFloat,
        hintSpacing: CGFloat,
        minimumWidth: CGFloat,
        maximumWidth: CGFloat
    ) -> HUDLayout {
        let padX = paddingX.rounded(.up)
        let padY = paddingY.rounded(.up)
        let spacing = hintSpacing.rounded(.up)
        let titleWidth = titleSize.width.rounded(.up)
        let titleHeight = titleSize.height.rounded(.up)
        let hintWidths = hintSizes.map { $0.width.rounded(.up) }
        let hintHeights = hintSizes.map { $0.height.rounded(.up) }
        let widestHint = hintWidths.max() ?? 0

        let naturalWidth = max(minimumWidth.rounded(.up), max(titleWidth, widestHint) + 2 * padX)
        let width = max(0, min(naturalWidth, maximumWidth.rounded(.down)))
        let innerWidth = max(0, width - 2 * padX)
        let height = 2 * padY + titleHeight + hintHeights.reduce(0) { $0 + spacing + $1 }

        let clampedTitleWidth = min(titleWidth, innerWidth)
        let titleY = height - padY - titleHeight
        let titleFrame = CGRect(
            x: ((width - clampedTitleWidth) / 2).rounded(.down),
            y: titleY,
            width: clampedTitleWidth,
            height: titleHeight
        )

        let blockWidth = min(widestHint, innerWidth)
        let hintX = max(padX, ((width - blockWidth) / 2).rounded(.down))
        var y = titleY
        var hintFrames: [CGRect] = []
        hintFrames.reserveCapacity(hintSizes.count)
        for index in hintSizes.indices {
            y -= spacing + hintHeights[index]
            hintFrames.append(CGRect(
                x: hintX,
                y: y,
                width: min(hintWidths[index], innerWidth),
                height: hintHeights[index]
            ))
        }
        return HUDLayout(
            contentSize: CGSize(width: width, height: height),
            titleFrame: titleFrame,
            hintFrames: hintFrames
        )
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

    /// Top-left corner (`GesturePoint`, y down) of a search menu of `size` opened at `anchor`: the
    /// pointer offset `SearchMenuLayout.pointerOffset` right of and below the anchor, moved into the
    /// visible frame of the anchor's screen. A menu larger than the frame is pinned to its lower edge.
    /// Returns `anchor` if no screen contains it (issue #229). Screens are index-aligned like `menuCenter`.
    static func searchMenuOrigin(
        for anchor: GesturePoint,
        size: CGSize,
        primaryScreenHeight: CGFloat,
        screenFrames: [CGRect],
        visibleFrames: [CGRect]
    ) -> GesturePoint {
        let topLeftFrames = screenFrames.map {
            CGRect(x: $0.minX, y: primaryScreenHeight - $0.maxY, width: $0.width, height: $0.height)
        }
        guard let index = indexOfScreen(containing: CGPoint(x: anchor.x, y: anchor.y), in: topLeftFrames),
              index < visibleFrames.count else {
            return anchor
        }
        let visible = visibleFrames[index]
        let visibleTopLeft = CGRect(
            x: visible.minX,
            y: primaryScreenHeight - visible.maxY,
            width: visible.width,
            height: visible.height
        )
        let offset = CGFloat(SearchMenuLayout.pointerOffset)
        let x = placedEdge(CGFloat(anchor.x) + offset, length: size.width, lower: visibleTopLeft.minX, upper: visibleTopLeft.maxX)
        let y = placedEdge(CGFloat(anchor.y) + offset, length: size.height, lower: visibleTopLeft.minY, upper: visibleTopLeft.maxY)
        return GesturePoint(x: Double(x), y: Double(y), timestamp: anchor.timestamp)
    }

    /// Start of an edge of `length`, rounded to whole points and kept inside `lower`…`upper`.
    /// A length larger than the range is pinned to `lower`.
    private static func placedEdge(_ start: CGFloat, length: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        guard length <= upper - lower else { return lower }
        return min(max(start.rounded(), lower), upper - length)
    }
}
