/// Point in a y-down coordinate space.
public struct OverlayPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Rectangle in a y-down coordinate space; (`x`, `y`) is the top-left corner.
public struct OverlayRect: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Places overlays on a screen (issue #177), the same way on every platform. All coordinates are y-down.
/// Called when an overlay is shown or its content changes, never per pointer event.
public enum OverlayPlacement {
    /// Distance to the screen edges, in logical units (points on macOS, logical pixels on Linux).
    public static let margin: Double = 24
    /// Distance between the pointer and an overlay placed at the pointer, in logical units.
    public static let pointerOffset: Double = 24

    /// Top-left origin of an overlay of `width` × `height` on `frame`, rounded down to whole units.
    ///
    /// - `.screen(p)`: `p` selects a point in the free range inside `margin` (0 = left/top margin,
    ///   1000 = right/bottom margin).
    /// - `.pointer`: `pointerOffset` right of and below `pointer`, clamped into `frame`. Without a usable
    ///   pointer it falls back to bottom center.
    ///
    /// An overlay larger than `frame` sits at the frame's top-left corner. Callers working in device
    /// pixels pass `margin` and `pointerOffset` already multiplied by the scale factor. Non-finite input
    /// gives the frame's origin (or 0, 0 if that is not finite either).
    public static func origin(
        for position: OverlayPosition,
        width: Double,
        height: Double,
        pointer: OverlayPoint?,
        in frame: OverlayRect,
        margin: Double = OverlayPlacement.margin,
        pointerOffset: Double = OverlayPlacement.pointerOffset
    ) -> OverlayPoint {
        let inputs = [width, height, frame.x, frame.y, frame.width, frame.height, margin, pointerOffset]
        guard inputs.allSatisfy(\.isFinite) else {
            return OverlayPoint(x: frame.x.isFinite ? frame.x : 0, y: frame.y.isFinite ? frame.y : 0)
        }

        func fixed(_ point: RelativePoint) -> OverlayPoint {
            OverlayPoint(
                x: frame.x + margin + Double(point.x) / Double(RelativePoint.scale) * (frame.width - 2 * margin - width),
                y: frame.y + margin + Double(point.y) / Double(RelativePoint.scale) * (frame.height - 2 * margin - height)
            )
        }

        let raw: OverlayPoint
        switch position {
        case .screen(let point):
            raw = fixed(point)
        case .pointer:
            if let pointer, pointer.x.isFinite, pointer.y.isFinite {
                raw = OverlayPoint(x: pointer.x + pointerOffset, y: pointer.y + pointerOffset)
            } else {
                raw = fixed(RelativePoint(x: 500, y: 1000))
            }
        }

        let maxX = frame.x + max(0, frame.width - width)
        let maxY = frame.y + max(0, frame.height - height)
        return OverlayPoint(
            x: min(max(raw.x, frame.x), maxX).rounded(.down),
            y: min(max(raw.y, frame.y), maxY).rounded(.down)
        )
    }

    /// Inverse of the `.screen` rule: the per-mille position whose origin is `origin`. Clamped to
    /// 0...1000. An axis without free space (frame minus margins minus overlay is not positive), and a
    /// non-finite value, give 500.
    public static func relativePoint(
        forOrigin origin: OverlayPoint,
        width: Double,
        height: Double,
        in frame: OverlayRect,
        margin: Double = OverlayPlacement.margin
    ) -> RelativePoint {
        func permille(origin: Double, frameStart: Double, free: Double) -> Int {
            guard free > 0, origin.isFinite, frameStart.isFinite, free.isFinite else { return 500 }
            let value = ((origin - frameStart - margin) / free * Double(RelativePoint.scale)).rounded()
            return Int(min(max(value, -1_000_000), 1_000_000))
        }
        return RelativePoint(
            x: permille(origin: origin.x, frameStart: frame.x, free: frame.width - 2 * margin - width),
            y: permille(origin: origin.y, frameStart: frame.y, free: frame.height - 2 * margin - height)
        )
    }
}

/// Geometry of the settings preview (a mini screen with a draggable placeholder), shared by macOS and
/// Linux so both draw and read positions the same way (issue #177).
public enum OverlayPreviewGeometry {
    public static let width: Double = 288
    public static let height: Double = 180
    /// `OverlayPlacement.margin` scaled from a 1440-wide screen to the preview: 24 × 288 / 1440 = 4.8.
    public static let margin: Double = OverlayPlacement.margin * width / 1440

    /// Which overlay the placeholder stands for.
    public enum Kind: Sendable {
        case hud
        case helpBar
    }

    /// Placeholder size as a fraction of the preview: HUD 0.12 × 0.07, help bar 0.45 × 0.12.
    public static func fraction(_ kind: Kind) -> (width: Double, height: Double) {
        switch kind {
        case .hud: (0.12, 0.07)
        case .helpBar: (0.45, 0.12)
        }
    }

    /// Placeholder rectangle in preview space (y-down). `.pointer` has no fixed place, so it is shown
    /// in the center.
    public static func placeholder(for position: OverlayPosition, kind: Kind) -> OverlayRect {
        let size = fraction(kind)
        let boxWidth = size.width * width
        let boxHeight = size.height * height
        let shown: OverlayPosition = position == .pointer ? .screen(RelativePoint(x: 500, y: 500)) : position
        let origin = OverlayPlacement.origin(
            for: shown,
            width: boxWidth,
            height: boxHeight,
            pointer: nil,
            in: OverlayRect(x: 0, y: 0, width: width, height: height),
            margin: margin
        )
        return OverlayRect(x: origin.x, y: origin.y, width: boxWidth, height: boxHeight)
    }

    /// Per-mille position for a placeholder whose top-left corner is (`x`, `y`) after a drag.
    public static func committedPoint(x: Double, y: Double, kind: Kind) -> RelativePoint {
        let size = fraction(kind)
        return OverlayPlacement.relativePoint(
            forOrigin: OverlayPoint(x: x, y: y),
            width: size.width * width,
            height: size.height * height,
            in: OverlayRect(x: 0, y: 0, width: width, height: height),
            margin: margin
        )
    }
}
