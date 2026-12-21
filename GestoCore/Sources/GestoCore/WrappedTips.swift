/// A tip: an action the user never performed, with the shortest global gesture bound to it.
public struct WrappedTip: Equatable, Sendable {
    public let action: GestureAction
    public let gesture: Gesture

    public init(action: GestureAction, gesture: Gesture) {
        self.action = action
        self.gesture = gesture
    }
}

/// Picks the tips of a yearly Wrapped (issue #222). The order is a fixed ranking in code, by usefulness,
/// not by usage, so the result is reproducible.
public enum WrappedTips {
    public static let maximumCount = 3

    /// Never suggested: quitting and closing a window are too easy to trigger by accident.
    /// The function menu is only useful in apps with a menu, so Wrapped never suggests it (decision 11).
    public static let excluded: Set<GestureAction> = [.quitApp, .closeWindow, .appFunctionMenu]

    /// Usefulness order. Together with `excluded` this covers every `GestureAction` exactly once.
    public static let ranking: [GestureAction] = [
        .back, .undo, .closeTab, .reopenTab, .openAppMenu, .forward, .redo,
        .hideApp, .find, .searchMenu, .switchApp, .newWindow, .save, .copy, .paste, .selectAll, .cut, .toggleSidebar,
        .spotlight, .screenshot, .rename, .newFolder, .saveAs, .italic, .openHelp, .openSettings, .openGestoSettings,
    ]

    /// The first `maximumCount` ranked actions that are not in `usedActions`, not in `disabledActions` and
    /// bound to at least one global gesture. Each gets the bound gesture with the fewest directions; ties
    /// go to the gesture with the smaller `description`.
    public static func tips(
        usedActions: Set<GestureAction>,
        bindings: ActionBindings,
        disabledActions: Set<GestureAction>
    ) -> [WrappedTip] {
        var boundGestures: [GestureAction: [Gesture]] = [:]
        for (gesture, bound) in bindings.actions {
            if case .builtIn(let action) = bound {
                boundGestures[action, default: []].append(gesture)
            }
        }
        var tips: [WrappedTip] = []
        for action in ranking where tips.count < maximumCount {
            guard !usedActions.contains(action), !disabledActions.contains(action),
                  let gestures = boundGestures[action],
                  let gesture = gestures.min(by: { lhs, rhs in
                      (lhs.directions.count, lhs.description) < (rhs.directions.count, rhs.description)
                  }) else { continue }
            tips.append(WrappedTip(action: action, gesture: gesture))
        }
        return tips
    }
}
