import AppKit
import GestoCore

/// Template image of a gesture with one or two directions for the HUD (issue #305), drawn from
/// `GestureGlyph`. Tinted by the image view, so it follows light and dark mode.
enum HUDGestureSymbol {
    static let side: CGFloat = 34
    static let padding: CGFloat = 2
    static let lineWidth: CGFloat = 3
    static let headLength: CGFloat = 8

    /// `nil` for gestures without a glyph (empty or more than two directions).
    static func image(for gesture: Gesture) -> NSImage? {
        guard let glyph = GestureGlyph(
            gesture,
            side: Double(side),
            padding: Double(padding),
            lineWidth: Double(lineWidth),
            headLength: Double(headLength)
        ) else { return nil }
        let width = lineWidth
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let line = NSBezierPath()
            line.lineWidth = width
            line.lineCapStyle = .round
            line.lineJoinStyle = .round
            for (index, point) in glyph.line.enumerated() {
                let cgPoint = NSPoint(x: point.x, y: point.y)
                if index == 0 {
                    line.move(to: cgPoint)
                } else {
                    line.line(to: cgPoint)
                }
            }
            line.stroke()
            let head = NSBezierPath()
            head.move(to: NSPoint(x: glyph.tip.x, y: glyph.tip.y))
            head.line(to: NSPoint(x: glyph.baseLeft.x, y: glyph.baseLeft.y))
            head.line(to: NSPoint(x: glyph.baseRight.x, y: glyph.baseRight.y))
            head.close()
            head.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
