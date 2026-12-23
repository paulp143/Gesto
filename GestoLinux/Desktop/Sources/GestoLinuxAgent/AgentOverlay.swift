#if os(Linux)
import CGestoGtk
import Glibc
import GestoAgentProtocol
import GestoLinuxKit

/// Turns the daemon's overlay messages into HUD, help bar and trail calls (issue #177). Main thread only:
/// the agent runs without Swift concurrency (see `AgentApp`), and every call here is plain synchronous GTK/X11.
///
/// Where a window goes is decided by `AgentOverlayLayout` (GestoCore's `OverlayPlacement`, the same function the
/// macOS overlays use); the C side only measures, shows and hides.
final class AgentOverlay {
    /// Opacity of the trail line in per mille, as on macOS (`TrailStyle.opacity` is 0.85).
    private static let trailOpacityPermille: Int32 = 850

    /// `true` on X11, where the overlay windows exist.
    private let canDrawOverlay: Bool
    /// `true` if the trail window can be created (32-bit visual, XShape).
    private let canDrawTrail: Bool
    private var style = OverlayStyleMessage.default
    /// Pointer at the start of the current stroke; the anchor of a HUD "at the pointer".
    private var strokePointer: (x: Int, y: Int)?
    /// `true` between a successful `strokeBegin` and the end of the stroke, so a trail is never shown without
    /// having been started.
    private var trailIsArmed = false
    private var effects = TrailEffectsMessage.none
    /// The points of the running stroke; `nil` without a trail.
    private var planner: TrailPlanner?

    init(canDrawOverlay: Bool, canDrawTrail: Bool) {
        self.canDrawOverlay = canDrawOverlay
        self.canDrawTrail = canDrawTrail
    }

    /// Handles the overlay messages and ignores the others (tray and problems belong to `AgentApp`).
    func handle(_ message: DaemonToAgent) {
        switch message {
        case .overlayStyle(let newStyle):
            style = newStyle
            if canDrawTrail {
                gesto_trail_set_style(
                    Int32(newStyle.trailWidth),
                    newStyle.trailColor ?? AgentOverlayLayout.defaultTrailColor,
                    Self.trailOpacityPermille
                )
            }
        case .trailEffects(let next):
            effects = next
        case .strokeBegin:
            guard canDrawOverlay else { return }
            strokePointer = currentPointer()
            trailIsArmed = false
            planner = nil
            if canDrawTrail, let pointer = strokePointer {
                var x = 0.0
                var y = 0.0
                gesto_trail_begin(Int32(pointer.x), Int32(pointer.y), &x, &y)
                var next = TrailPlanner(lineWidth: Double(style.trailWidth), effects: effects)
                next.begin(x: x, y: y)
                planner = next
                trailIsArmed = true
            }
        case .hudShow:
            // Only the trail appears here. The HUD itself appears with its first content (`hudUpdate`), so it
            // never shows the text of the previous stroke, and it is mapped after the trail, so it lies on top.
            if trailIsArmed {
                gesto_trail_show()
                drawToPointer()
            }
        case .hudUpdate(let arrows, let label):
            guard canDrawOverlay else { return }
            var width: Int32 = 0
            var height: Int32 = 0
            gesto_hud_set_content(arrows, label, &width, &height)
            placeHUD(width: width, height: height, pointer: strokePointer)
        case .hudHide:
            guard canDrawOverlay else { return }
            gesto_hud_hide()
            if canDrawTrail { gesto_trail_hide() }
            strokePointer = nil
            trailIsArmed = false
            planner = nil
        case .hudText(let text, let milliseconds):
            guard canDrawOverlay else { return }
            var width: Int32 = 0
            var height: Int32 = 0
            gesto_hud_set_content(text, "", &width, &height)
            // A hint outside a stroke appears where the pointer is now.
            placeHUD(width: width, height: height, pointer: nil)
            gesto_hud_hide_after(UInt32(clamping: milliseconds))
        case .helpBar(let title, let rows, let seconds):
            guard canDrawOverlay else { return }
            showHelpBar(title: title, rows: rows, seconds: seconds)
        case .helpBarHide:
            if canDrawOverlay { gesto_help_bar_hide() }
        case .trailPoint:
            if trailIsArmed { drawToPointer() }
        case .tray, .problem, .updateSetting, .searchMenuOpen, .searchMenuClose, .launchFiles, .functionMenuOpen, .functionMenuClose,
             .pageWatch, .pageRecheck:
            break
        }
    }

    // MARK: Trail

    private func drawToPointer() {
        var x = 0.0
        var y = 0.0
        guard gesto_trail_pointer(&x, &y) == 1, let repaint = planner?.add(x: x, y: y) else { return }
        let arrow = repaint.arrow ?? []
        let area = repaint.area
        arrow.withUnsafeBufferPointer { arrowPointer in
            gesto_trail_paint(
                Int32(area.x), Int32(area.y), Int32(area.width), Int32(area.height), repaint.replacesArea ? 1 : 0,
                repaint.coordinates, repaint.runLengths, Int32(repaint.runLengths.count),
                repaint.arrow == nil ? nil : arrowPointer.baseAddress, repaint.glowRadius
            )
        }
    }

    // MARK: Placement

    private func currentPointer() -> (x: Int, y: Int)? {
        var x: Int32 = 0
        var y: Int32 = 0
        guard gesto_overlay_pointer(&x, &y) == 1 else { return nil }
        return (Int(x), Int(y))
    }

    private func workArea(around point: (x: Int, y: Int)?) -> (rect: DeviceRect, scale: Int) {
        let reference = point ?? (x: 0, y: 0)
        var x: Int32 = 0
        var y: Int32 = 0
        var width: Int32 = 0
        var height: Int32 = 0
        var scale: Int32 = 1
        gesto_overlay_workarea(Int32(reference.x), Int32(reference.y), &x, &y, &width, &height, &scale)
        return (DeviceRect(x: Int(x), y: Int(y), width: Int(width), height: Int(height)), Int(scale))
    }

    /// Shows the HUD for `style.hud`. `pointer` is the stroke start; without one the pointer is read now.
    private func placeHUD(width: Int32, height: Int32, pointer: (x: Int, y: Int)?) {
        let reference = pointer ?? currentPointer()
        let area = workArea(around: reference)
        let origin = AgentOverlayLayout.origin(
            anchor: style.hud,
            width: Int(width),
            height: Int(height),
            pointer: reference,
            workArea: area.rect,
            scale: area.scale
        )
        gesto_hud_show_at(Int32(origin.x), Int32(origin.y), width, height)
    }

    private func showHelpBar(title: String, rows: [HelpBarRow], seconds: Int) {
        let arrows: [UnsafeMutablePointer<CChar>?] = rows.map { strdup($0.arrows) }
        let labels: [UnsafeMutablePointer<CChar>?] = rows.map { strdup($0.label) }
        defer {
            arrows.forEach { free($0) }
            labels.forEach { free($0) }
        }
        let arrowPointers: [UnsafePointer<CChar>?] = arrows.map { $0.map { UnsafePointer($0) } }
        let labelPointers: [UnsafePointer<CChar>?] = labels.map { $0.map { UnsafePointer($0) } }
        var width: Int32 = 0
        var height: Int32 = 0
        gesto_help_bar_set_content(title, arrowPointers, labelPointers, Int32(rows.count), &width, &height)
        // The help bar appears where the pointer is when it is shown; "at the pointer" follows it.
        let pointer = currentPointer()
        let area = workArea(around: pointer)
        let origin = AgentOverlayLayout.origin(
            anchor: style.helpBar,
            width: Int(width),
            height: Int(height),
            pointer: pointer,
            workArea: area.rect,
            scale: area.scale
        )
        gesto_help_bar_show_at(Int32(origin.x), Int32(origin.y), width, height, UInt32(clamping: seconds))
    }
}
#endif
