import GestoCore

/// Window side of the live feedback. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol GestureFeedbackSurface: AnyObject {
    /// Shows the trail window on the screen containing `origin` (GesturePoint coordinates).
    func beginStroke(at origin: GesturePoint)
    /// Redraws the trail. Implementations must not keep `points` (copy-on-write on the next append).
    func setTrail(_ points: [GesturePoint])
    /// Shows the HUD with `text` at the bottom of the stroke's screen.
    func setHUDText(_ text: String)
    func hideTrail()
    func hideHUD()
}

/// Turns stroke feedback into surface calls: trail points, arrow text and the short linger after
/// a recognized gesture. Holds no windows itself, so it is unit-tested with fakes.
@MainActor
final class GestureFeedbackController: GestureFeedbackPresenter {
    static let lingerDuration: Duration = .milliseconds(600)
    static let overflowText = "Zu viele Richtungen"

    private let surface: any GestureFeedbackSurface
    private let timer: any OneShotTimer
    /// Name shown after the arrows, `nil` for an unbound gesture. Called only when a direction is
    /// added and once at the end of a stroke, never per pointer event.
    private let label: @MainActor (Gesture) -> String?
    private var trail: StrokeTrail
    /// Merged directions of the current stroke. Capacity is reserved once; cleared per stroke.
    private var directions: [Direction]
    private var isOverflowShown = false
    /// `true` while a stroke is visible (trail and HUD may be on screen).
    private(set) var isStrokeVisible = false

    init(
        surface: any GestureFeedbackSurface,
        timer: any OneShotTimer,
        trail: StrokeTrail = StrokeTrail(),
        label: @escaping @MainActor (Gesture) -> String? = { _ in nil }
    ) {
        self.surface = surface
        self.timer = timer
        self.label = label
        self.trail = trail
        self.directions = []
        self.directions.reserveCapacity(8)
    }

    /// HUD text for `gesture`: its arrows, then the bound action's name if there is one.
    private func hudText(for gesture: Gesture) -> String {
        guard let name = label(gesture) else { return gesture.description }
        return "\(gesture.description) · \(name)"
    }

    func present(_ feedback: StrokeFeedback) {
        switch feedback {
        case .none:
            return
        case .update(let update):
            present(update)
        case .end(let end):
            finish(end)
        }
    }

    private func present(_ update: StrokeFeedbackUpdate) {
        if update.isFirst || !isStrokeVisible {
            timer.cancel()
            trail.reset()
            trail.append(update.origin)
            directions.removeAll(keepingCapacity: true)
            isOverflowShown = false
            isStrokeVisible = true
            surface.beginStroke(at: update.origin)
        }
        if trail.append(update.point) {
            surface.setTrail(trail.points)
        }
        if update.isOverflowed {
            if !isOverflowShown {
                isOverflowShown = true
                surface.setHUDText(Self.overflowText)
            }
        } else if let direction = update.addedDirection {
            directions.append(direction)
            surface.setHUDText(hudText(for: Gesture(directions)))
        }
    }

    private func finish(_ end: StrokeFeedbackEnd) {
        guard isStrokeVisible else { return }
        isStrokeVisible = false
        trail.reset()
        surface.hideTrail()
        switch end {
        case .recognized(let gesture):
            surface.setHUDText(hudText(for: gesture))
            timer.schedule(after: Self.lingerDuration) { [surface] in
                surface.hideHUD()
            }
        case .discarded:
            timer.cancel()
            surface.hideHUD()
        }
    }
}
