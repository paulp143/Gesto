/// Connects the input hook to the platform performer: resolves each recognized gesture and
/// performs it only if bound and enabled (issue #53). Disabled actions send no shortcut.
@MainActor
public final class GestureActionDispatcher {
    /// Current bindings and switches. The platform layer updates `disabledActions` when the
    /// settings change, and `ProfileSwitcher` replaces `bindings` when the active app changes;
    /// reads on the hot path are plain property reads.
    public var resolver: ActionResolver
    private let performer: any GestureActionPerformer

    public init(resolver: ActionResolver, performer: any GestureActionPerformer) {
        self.resolver = resolver
        self.performer = performer
    }

    /// Applies the action switches of `settings` to the resolver. The platform layer calls this
    /// at launch and on every settings change; the bindings stay untouched.
    public func apply(_ settings: GestoSettings) {
        resolver.disabledActions = settings.disabledActions
    }

    /// Called synchronously from the input hook for every recognized gesture. Returns the
    /// resolution for logging. Never throws.
    @discardableResult
    public func dispatch(_ gesture: Gesture) -> ActionResolution {
        let resolution = resolver.resolve(gesture)
        // The input source opens the menu itself; the performer has no access to it.
        if let action = resolution.actionToPerform, action != .builtIn(.openAppMenu) {
            performer.perform(action)
        }
        return resolution
    }
}
