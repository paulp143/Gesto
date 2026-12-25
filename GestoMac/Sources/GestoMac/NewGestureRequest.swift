import Foundation
import GestoCore

/// The action chosen in the gesture dialog.
enum NewGestureAction: Equatable {
    case existing(ActionReference)
    case recorded(KeyCombination)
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
        case invalidName
    }
}

/// What saving the gesture dialog does, checked against the settings at that moment.
struct NewGestureRequest {
    let scope: GestureBindingScope
    let gesture: GestoGesture
    let action: NewGestureAction
    /// Name typed for a recorded shortcut; blank takes the keys as the name.
    let shortcutTitle: String
    /// The binding the user agreed to replace.
    let replacing: ActionReference?

    /// The confirmation gesture stays free while confirmation is on, so quitting can always be confirmed.
    /// With confirmation off only "quit app" is kept away from it.
    static func isLocked(
        _ gesture: GestoGesture, for reference: ActionReference?, confirmation: QuitConfirmation
    ) -> Bool {
        gesture == confirmation.gesture && (confirmation.isEnabled || reference == .builtIn(.quitApp))
    }

    private var typedTitle: String { shortcutTitle.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// `false` for a typed name the core does not store.
    var hasValidTitle: Bool { typedTitle.isEmpty || UserShortcut.normalizedTitle(typedTitle) != nil }

    /// The shortcut a recorded combination uses instead of adding one: the same keys, and the same name if
    /// one was typed. Two shortcuts with the same keys and different names are allowed on purpose.
    func reusedShortcut(in settings: GestoSettings) -> UserShortcut? {
        guard case .recorded(let keys) = action else { return nil }
        let sameKeys = settings.userShortcuts.filter { $0.keys == keys }
        guard !typedTitle.isEmpty else { return sameKeys.first }
        let name = UserShortcut.normalizedTitle(typedTitle)
        return sameKeys.first { UserShortcut.normalizedTitle($0.title) == name }
    }

    /// Changes `settings` only if the outcome is `.saved`.
    func apply(
        to settings: inout GestoSettings, defaults: ActionMap, makeID: () -> String
    ) -> NewGestureOutcome {
        guard scope.canStore(in: settings) else { return .refused(.scopeUnavailable) }
        guard !gesture.isEmpty else { return .refused(.incomplete) }
        var next = settings
        let reference: ActionReference
        switch action {
        case .existing(let chosen):
            reference = chosen
        case .recorded(let keys):
            if let reused = reusedShortcut(in: next) {
                reference = .userShortcut(id: reused.id)
            } else {
                let title = typedTitle.isEmpty ? UserShortcutsSettingsModel.keysText(keys) : typedTitle
                guard let added = next.addUserShortcut(title: title, keys: keys, id: makeID()) else {
                    return .refused(.invalidName)
                }
                reference = .userShortcut(id: added.id)
            }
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
