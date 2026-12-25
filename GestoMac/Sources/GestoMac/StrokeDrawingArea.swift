import AppKit
import GestoCore
import SwiftUI

/// The drawing field of the gesture dialog: every mouse button draws. The stroke lives only here and in the
/// receiver of `onStroke`; its points are never stored or logged.
struct StrokeDrawingArea: NSViewRepresentable {
    /// Fixed size of the field in points.
    static let size = CGSize(width: 380, height: 200)

    let presence: GestureDialogPresence
    let lineWidth: CGFloat
    /// `nil`: the accent colour.
    let color: CGColor?
    /// Centred text of the empty field, `nil` for none.
    let hint: String?
    /// Points of the stroke with the origin at the top left of the field.
    let onStroke: @MainActor (GestureDrawing.Phase, Double, Double) -> Void

    func makeNSView(context: Context) -> StrokeDrawingView {
        let view = StrokeDrawingView(presence: presence)
        update(view)
        return view
    }

    func updateNSView(_ view: StrokeDrawingView, context: Context) {
        update(view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: StrokeDrawingView, context: Context) -> CGSize? {
        Self.size
    }

    private func update(_ view: StrokeDrawingView) {
        view.lineWidth = lineWidth
        view.color = color
        view.hint = hint
        view.onStroke = onStroke
    }
}

/// The AppKit view of `StrokeDrawingArea`. Flipped, so y grows downwards like the recognizer expects it.
final class StrokeDrawingView: NSView, GestureDialogSurface {
    var lineWidth: CGFloat = 4
    var color: CGColor?
    /// Drawn by the view itself, so it takes no mouse events and is no element of its own for VoiceOver.
    var hint: String? {
        didSet {
            guard hint != oldValue else { return }
            needsDisplay = true
        }
    }
    var onStroke: @MainActor (GestureDrawing.Phase, Double, Double) -> Void = { _, _, _ in }
    /// Number of the topmost window at a screen point. Replaced in tests.
    var windowNumber: @MainActor (NSPoint) -> Int = {
        NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: 0)
    }

    private let presence: GestureDialogPresence
    /// Button of the running stroke, `nil` without one.
    private var activeButton: Int?
    private var points: [NSPoint] = []

    init(presence: GestureDialogPresence) {
        self.presence = presence
        super.init(frame: NSRect(origin: .zero, size: StrokeDrawingArea.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(Localization.text(de: "Zeichenfeld für die Geste", en: "Drawing area for the gesture"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func menu(for event: NSEvent) -> NSMenu? { nil }

    // MARK: Stroke

    /// A new press always starts a new stroke, so a lost release blocks nothing; other buttons are ignored.
    func handle(_ phase: GestureDrawing.Phase, button: Int, at point: NSPoint) {
        switch phase {
        case .began:
            activeButton = button
            points = [point]
        case .moved:
            guard button == activeButton else { return }
            points.append(point)
        case .ended, .cancelled:
            guard button == activeButton else { return }
            activeButton = nil
            points = []
        }
        needsDisplay = true
        onStroke(phase, point.x, point.y)
    }

    private func handle(_ phase: GestureDrawing.Phase, _ event: NSEvent) {
        handle(phase, button: event.buttonNumber, at: convert(event.locationInWindow, from: nil))
    }

    override func mouseDown(with event: NSEvent) { handle(.began, event) }
    override func mouseDragged(with event: NSEvent) { handle(.moved, event) }
    override func mouseUp(with event: NSEvent) { handle(.ended, event) }
    override func rightMouseDown(with event: NSEvent) { handle(.began, event) }
    override func rightMouseDragged(with event: NSEvent) { handle(.moved, event) }
    override func rightMouseUp(with event: NSEvent) { handle(.ended, event) }
    override func otherMouseDown(with event: NSEvent) { handle(.began, event) }
    override func otherMouseDragged(with event: NSEvent) { handle(.moved, event) }
    override func otherMouseUp(with event: NSEvent) { handle(.ended, event) }

    // MARK: Presence

    var isOnScreen: Bool { window?.isVisible == true && !isHiddenOrHasHiddenAncestor }

    func isTopmost(at screenPoint: NSPoint) -> Bool {
        guard let window, bounds.contains(convert(window.convertPoint(fromScreen: screenPoint), from: nil)) else {
            return false
        }
        return windowNumber(screenPoint) == window.windowNumber
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            presence.attach(self)
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        guard newWindow == nil else { return }
        if let button = activeButton {
            handle(.cancelled, button: button, at: points.last ?? .zero)
        }
        presence.detach(self)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let frame = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        NSColor.quaternaryLabelColor.withAlphaComponent(0.06).setFill()
        frame.fill()
        NSColor.separatorColor.setStroke()
        frame.stroke()
        if let hint, activeButton == nil {
            drawHint(hint)
        }
        guard points.count > 1 else { return }
        let path = NSBezierPath()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: points[0])
        for point in points.dropFirst() {
            path.line(to: point)
        }
        (color.flatMap(NSColor.init(cgColor:)) ?? .controlAccentColor).setStroke()
        path.stroke()
    }

    private func drawHint(_ hint: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let text = NSAttributedString(string: hint, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ])
        let area = bounds.insetBy(dx: 16, dy: 16)
        let height = text.boundingRect(with: area.size, options: [.usesLineFragmentOrigin]).height
        text.draw(in: NSRect(x: area.minX, y: bounds.midY - height / 2, width: area.width, height: height))
    }
}
