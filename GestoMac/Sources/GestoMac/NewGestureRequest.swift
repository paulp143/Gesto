import GestoCore

/// The action chosen in the gesture dialog.
enum NewGestureAction: Equatable {
    case existing(ActionReference)
}

enum NewGestureOutcome: Equatable {
    case saved
    /// Nothing was changed.
    case refused(Refusal)

    enum Refusal: Equatable {
        case incomplete
        case scopeUnavailable
        case quitConfirmation
        /// The gesture has a binding the user did not agree to replace.
        case occupied
        case actionUnavailable
    }
}

/// What saving the gesture dialog does, checked against the settings at that moment.
struct NewGestureRequest {
    let scope: GestureBindingScope
    let gesture: GestoGesture
    let action: NewGestureAction
    /// The binding the user agreed to replace.
    let replacing: ActionReference?

    /// The confirmation gesture stays free while confirmation is on, so quitting can always be confirmed.
    /// With confirmation off only "quit app" is kept away from it.
    static func isLocked(
        _ gesture: GestoGesture, for reference: ActionReference?, confirmation: QuitConfirmation
    ) -> Bool {
        gesture == confirmation.gesture && (confirmation.isEnabled || reference == .builtIn(.quitApp))
    }

    /// Changes `settings` only if the outcome is `.saved`.
    func apply(to settings: inout GestoSettings, defaults: ActionMap) -> NewGestureOutcome {
        guard scope.canStore(in: settings) else { return .refused(.scopeUnavailable) }
        guard !gesture.isEmpty else { return .refused(.incomplete) }
        var next = settings
        let reference: ActionReference
        switch action {
        case .existing(let chosen):
            reference = chosen
        }
        if Self.isLocked(gesture, for: reference, confirmation: next.quitConfirmation) {
            return .refused(.quitConfirmation)
        }
        guard scope.boundAction(for: reference, in: next) != nil else { return .refused(.actionUnavailable) }
        if let existing = scope.reference(for: gesture, in: next, defaults: defaults),
           !existing.matches(reference), existing != replacing {
            return .refused(.occupied)
        }
        guard scope.bind(reference, to: gesture, in: &next, defaults: defaults) else {
            return .refused(.actionUnavailable)
        }
        if case .builtIn(let builtIn) = reference {
            next.setAction(builtIn, enabled: true)
        }
        settings = next
        return .saved
    }
}
