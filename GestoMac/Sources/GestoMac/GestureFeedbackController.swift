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
    private var trail: StrokeTrail
    /// Arrows of the current stroke. Capacity is reserved once; cleared per stroke.
    private var hudText: String
    private var isOverflowShown = false
    /// `true` while a stroke is visible (trail and HUD may be on screen).
    private(set) var isStrokeVisible = false

    init(surface: any GestureFeedbackSurface, timer: any OneShotTimer, trail: StrokeTrail = StrokeTrail()) {
        self.surface = surface
        self.timer = timer
        self.trail = trail
        self.hudText = ""
        self.hudText.reserveCapacity(32)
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
            hudText.removeAll(keepingCapacity: true)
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
            hudText.append(direction.symbol)
            surface.setHUDText(hudText)
        }
    }

    private func finish(_ end: StrokeFeedbackEnd) {
        guard isStrokeVisible else { return }
        isStrokeVisible = false
        trail.reset()
        surface.hideTrail()
        switch end {
        case .recognized(let gesture):
            surface.setHUDText(gesture.description)
            timer.schedule(after: Self.lingerDuration) { [surface] in
                surface.hideHUD()
            }
        case .discarded:
            timer.cancel()
            surface.hideHUD()
        }
    }
}
