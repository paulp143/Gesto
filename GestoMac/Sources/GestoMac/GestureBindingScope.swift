import GestoCore

/// Where the gesture dialog reads and writes bindings.
enum GestureBindingScope: Equatable {
    case global

    /// `false` if a binding cannot be stored in this scope right now.
    func canStore(in settings: GestoSettings) -> Bool {
        switch self {
        case .global: true
        }
    }

    /// What `gesture` is bound to in this scope, also a reference that no longer resolves.
    func reference(for gesture: GestoGesture, in settings: GestoSettings, defaults: ActionMap) -> ActionReference? {
        switch self {
        case .global: settings.globalReference(for: gesture, defaults: defaults)
        }
    }

    /// Every gesture of this scope that triggers `reference`, in hint order.
    func gestures(for reference: ActionReference, in settings: GestoSettings, defaults: ActionMap) -> [GestoGesture] {
        switch self {
        case .global: settings.globalGestures(for: reference, defaults: defaults)
        }
    }

    /// The action behind `reference`; `nil` if it does not exist (any more).
    func boundAction(for reference: ActionReference, in settings: GestoSettings) -> BoundAction? {
        switch self {
        case .global: settings.boundAction(for: reference)
        }
    }

    @MainActor
    func choiceGroups(in settings: GestoSettings) -> [GlobalBindingsSettingsModel.ChoiceGroup] {
        switch self {
        case .global: GlobalBindingsSettingsModel.choiceGroups(userShortcuts: settings.userShortcuts)
        }
    }

    /// Binds `reference` to `gesture`. `false` if the core refused it.
    func bind(
        _ reference: ActionReference, to gesture: GestoGesture, in settings: inout GestoSettings, defaults: ActionMap
    ) -> Bool {
        switch self {
        case .global:
            settings.setGlobalBinding(reference, for: gesture, defaults: defaults)
        }
        // The core refuses silently, so the result is read back.
        return self.reference(for: gesture, in: settings, defaults: defaults)?.matches(reference) == true
    }
}
