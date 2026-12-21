/// Connects the input hook to the platform performer: resolves each recognized gesture and
/// performs it only if bound and enabled (issue #53). Disabled actions send no shortcut.
@MainActor
public final class GestureActionDispatcher {
    /// Current bindings and switches. The platform layer updates `disabledActions` when the
    /// settings change, and `ProfileSwitcher` replaces `bindings` when the active app changes;
    /// reads on the hot path are plain property reads.
    public var resolver: ActionResolver
    private let performer: any GestureActionPerformer

    /// Copied from the settings by `apply(_:)` (issue #77).
    public private(set) var quitConfirmation: QuitConfirmation = .default
    /// The confirmation gesture while a quit waits for it (issue #77), else `nil`. No timer:
    /// only a gesture, `cancelPendingConfirmation()` or a changed `quitConfirmation` ends it.
    public private(set) var pendingConfirmation: Gesture? {
        didSet {
            if pendingConfirmation != oldValue { onPendingConfirmationChange?(pendingConfirmation) }
            if pendingConfirmation == nil { pendingQuitGesture = nil }
        }
    }
    /// Fires only on actual changes; the platform shows or hides the hint. Called synchronously
    /// (possibly inside the input hook), so it must return quickly.
    public var onPendingConfirmationChange: (@MainActor (Gesture?) -> Void)?
    /// Fires once per performed action, right before the performer runs (issue #214), so the frontmost app
    /// it reads is the app the gesture was drawn in, not the app an action such as "activate app" or "hide"
    /// has just brought forward. The performer cannot fail visibly, so nothing is counted that was not meant
    /// to be performed. Never for unbound, disabled, awaiting or cancelled resolutions, and never for
    /// openAppMenu or searchMenu (the input source reports the opened menu itself). For a confirmed quit, `gesture` is the quit
    /// gesture that started the confirmation. Runs inside the input hook, so it must return quickly.
    public var onPerform: (@MainActor (Gesture, BoundAction) -> Void)?
    /// The quit gesture that started the pending confirmation, so a confirmed quit is counted under it.
    /// Cleared whenever `pendingConfirmation` becomes `nil`.
    private var pendingQuitGesture: Gesture?

    public var isAwaitingConfirmation: Bool { pendingConfirmation != nil }

    public init(resolver: ActionResolver, performer: any GestureActionPerformer) {
        self.resolver = resolver
        self.performer = performer
    }

    /// Applies the action switches and the quit confirmation of `settings`. The platform layer
    /// calls this at launch and on every settings change; the bindings stay untouched. A changed
    /// confirmation cancels a pending one.
    public func apply(_ settings: GestoSettings) {
        resolver.disabledActions = settings.disabledActions
        if settings.quitConfirmation != quitConfirmation {
            quitConfirmation = settings.quitConfirmation
            pendingConfirmation = nil
        }
    }

    /// What `dispatch` would return for `gesture`, without side effects. Cheap: one comparison or
    /// one resolver lookup. Used for the HUD label and the menu check.
    public func preview(_ gesture: Gesture) -> ActionResolution {
        if let confirmation = pendingConfirmation {
            guard gesture == confirmation else { return .confirmationCancelled }
            return resolver.disabledActions.contains(.quitApp) ? .disabled(.quitApp) : .enabled(.builtIn(.quitApp))
        }
        let resolution = resolver.resolve(gesture)
        if resolution == .enabled(.builtIn(.quitApp)), quitConfirmation.isEnabled {
            return .awaitingConfirmation(quitConfirmation.gesture)
        }
        return resolution
    }

    /// Called synchronously from the input hook for every recognized gesture. Returns the
    /// resolution for logging. Never throws. Any recognized gesture ends a pending confirmation;
    /// only `.awaitingConfirmation` starts one. A cancelling stroke performs nothing.
    @discardableResult
    public func dispatch(_ gesture: Gesture) -> ActionResolution {
        let startedQuit = pendingQuitGesture
        let resolution = preview(gesture)
        if case .awaitingConfirmation(let confirmation) = resolution {
            pendingConfirmation = confirmation
            pendingQuitGesture = gesture
        } else {
            pendingConfirmation = nil
        }
        // The input source opens the app, search and function menus itself; the performer has no access to them.
        if let action = resolution.actionToPerform, !Self.isHandledByInputSource(action) {
            // A confirmed quit is counted under the quit gesture that started it (issue #214).
            let counted = action == .builtIn(.quitApp) ? (startedQuit ?? gesture) : gesture
            onPerform?(counted, action)
            performer.perform(action)
        }
        return resolution
    }

    /// Ends a pending confirmation without quitting (plain click, discarded stroke, app switch,
    /// paused input). Idempotent.
    public func cancelPendingConfirmation() {
        pendingConfirmation = nil
    }
}

private extension GestureActionDispatcher {
    /// `true` for a built-in action that the input source opens itself, so the performer never sees it.
    static func isHandledByInputSource(_ action: BoundAction) -> Bool {
        if case .builtIn(let builtIn) = action { return builtIn.isHandledByInputSource }
        return false
    }
}
