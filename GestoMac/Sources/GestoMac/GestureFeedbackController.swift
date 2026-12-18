import GestoCore

/// Window side of the live feedback. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol GestureFeedbackSurface: AnyObject {
    /// Shows the trail window on the screen containing `origin` (GesturePoint coordinates).
    func beginStroke(at origin: GesturePoint)
    /// Redraws the trail. Implementations must not keep `points` (copy-on-write on the next append).
    func setTrail(_ points: [GesturePoint])
    /// Shows the HUD at the bottom of the stroke's screen: `text` on top and below it up to
    /// `GestureFeedbackController.maximumHints` hint lines (possible next gestures, issue #27).
    /// `hints == []` shows `text` alone.
    func setHUDText(_ text: String, hints: [String])
    /// Shows `gesture` in the HUD (issue #305): a symbol for one or two directions, the arrow text for more,
    /// and `name` (the bound action, `nil` if unbound) to the right of it. Hint lines as in `setHUDText`.
    func setHUDGesture(_ gesture: Gesture, name: String?, hints: [String])
    func hideTrail()
    func hideHUD()
}

/// Turns stroke feedback into surface calls: trail points, arrow text and the short linger after
/// a recognized gesture. Holds no windows itself, so it is unit-tested with fakes.
@MainActor
final class GestureFeedbackController: GestureFeedbackPresenter {
    static let lingerDuration: Duration = .milliseconds(600)
    /// How long a short hint stays (issue #80: app not available).
    static let transientTextDuration: Duration = .seconds(2)
    static var overflowText: String { Localization.text(de: "Zu viele Richtungen", en: "Too many directions") }
    /// Most hint lines shown below the arrows (issue #27).
    static let maximumHints = 3

    private let surface: any GestureFeedbackSurface
    private let timer: any OneShotTimer
    /// Name shown next to the gesture symbol, `nil` for an unbound gesture. Called only when a direction is
    /// added and once at the end of a stroke, never per pointer event.
    private let label: @MainActor (Gesture) -> String?
    /// Lines for the possible next gestures below the arrows (issue #27). Called only when a
    /// direction is added, never per pointer event and not at the end of a stroke.
    private let hints: @MainActor (Gesture) -> [String]
    private var trail: StrokeTrail
    /// Merged directions of the current stroke. Capacity is reserved once; cleared per stroke.
    private var directions: [Direction]
    private var isOverflowShown = false
    /// `true` while a stroke is visible (trail and HUD may be on screen).
    private(set) var isStrokeVisible = false
    /// `true` between a recognized end and the linger timer (the HUD shows the final gesture).
    private var isLingering = false
    /// `true` while a persistent hint (issue #77) is the HUD content. A finished stroke replaces it.
    private(set) var isPersistentTextShown = false

    init(
        surface: any GestureFeedbackSurface,
        timer: any OneShotTimer,
        trail: StrokeTrail = StrokeTrail(),
        label: @escaping @MainActor (Gesture) -> String? = { _ in nil },
        hints: @escaping @MainActor (Gesture) -> [String] = { _ in [] }
    ) {
        self.surface = surface
        self.timer = timer
        self.label = label
        self.hints = hints
        self.trail = trail
        self.directions = []
        self.directions.reserveCapacity(8)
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
            isLingering = false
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
                surface.setHUDText(Self.overflowText, hints: [])
            }
        } else if let direction = update.addedDirection {
            directions.append(direction)
            let gesture = Gesture(directions)
            surface.setHUDGesture(gesture, name: label(gesture), hints: Array(hints(gesture).prefix(Self.maximumHints)))
        }
    }

    /// Ends the HUD linger after a recognized gesture right away (issue #29: the help bar takes the
    /// bottom of the screen). No-op unless lingering; never touches a visible stroke.
    func endLinger() {
        guard isLingering else { return }
        isLingering = false
        timer.cancel()
        surface.hideHUD()
    }

    /// Shows `text` in the HUD until `hidePersistentText()` (issue #77). Ends a linger without
    /// scheduling anything, so no timer runs. A following stroke draws over it as usual.
    func showPersistentText(_ text: String) {
        timer.cancel()
        isLingering = false
        isPersistentTextShown = true
        surface.setHUDText(text, hints: [])
    }

    /// Ends the persistent hint. Hides the HUD only when no stroke is visible and no linger runs;
    /// a finished stroke's linger hides it on its own. No-op without a shown persistent hint.
    func hidePersistentText() {
        guard isPersistentTextShown else { return }
        isPersistentTextShown = false
        if !isStrokeVisible && !isLingering {
            surface.hideHUD()
        }
    }

    /// Shows `text` alone for `transientTextDuration`, replacing a linger or persistent hint.
    /// Skipped while a stroke is visible. Uses the existing one-shot timer; nothing runs otherwise.
    func showTransientText(_ text: String) {
        guard !isStrokeVisible else { return }
        timer.cancel()
        isPersistentTextShown = false
        surface.setHUDText(text, hints: [])
        isLingering = true
        timer.schedule(after: Self.transientTextDuration) { [weak self, surface] in
            self?.isLingering = false
            surface.hideHUD()
        }
    }

    private func finish(_ end: StrokeFeedbackEnd) {
        guard isStrokeVisible else { return }
        isStrokeVisible = false
        // The finished stroke replaces the persistent hint, so it must not hide the HUD a second time.
        isPersistentTextShown = false
        trail.reset()
        surface.hideTrail()
        switch end {
        case .recognized(let gesture):
            surface.setHUDGesture(gesture, name: label(gesture), hints: [])
            isLingering = true
            timer.schedule(after: Self.lingerDuration) { [weak self, surface] in
                self?.isLingering = false
                surface.hideHUD()
            }
        case .discarded:
            isLingering = false
            timer.cancel()
            surface.hideHUD()
        }
    }
}
