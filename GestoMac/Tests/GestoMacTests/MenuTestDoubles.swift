import GestoCore

/// Records every `MenuFeedback` it receives, in order.
@MainActor
final class RecordingMenuPresenter: MenuPresenter {
    private(set) var feedback: [MenuFeedback] = []

    func present(_ feedback: MenuFeedback) {
        self.feedback.append(feedback)
    }
}

/// Records every call of the controller on its surface, in order.
@MainActor
final class RecordingMenuPanelSurface: MenuPanelSurface {
    enum Call: Equatable {
        case show(MenuPanelContent, GesturePoint)
        case setHighlight(MenuDirection?)
        case hide
    }

    private(set) var calls: [Call] = []

    func show(_ content: MenuPanelContent, at anchor: GesturePoint) {
        calls.append(.show(content, anchor))
    }

    func setHighlight(_ direction: MenuDirection?) {
        calls.append(.setHighlight(direction))
    }

    func hide() {
        calls.append(.hide)
    }
}
