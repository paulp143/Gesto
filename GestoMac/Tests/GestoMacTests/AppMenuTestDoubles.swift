import GestoCore

/// Records every `AppMenuFeedback` it receives, in order.
@MainActor
final class RecordingAppMenuPresenter: AppMenuPresenter {
    private(set) var feedback: [AppMenuFeedback] = []

    func present(_ feedback: AppMenuFeedback) {
        self.feedback.append(feedback)
    }
}

/// Records every call of the controller on its surface, in order.
@MainActor
final class RecordingAppMenuPanelSurface: AppMenuPanelSurface {
    enum Call: Equatable {
        case show(MenuSlots<LauncherApp>, GesturePoint)
        case setHighlight(MenuDirection?)
        case hide
    }

    private(set) var calls: [Call] = []

    func show(_ apps: MenuSlots<LauncherApp>, at center: GesturePoint) {
        calls.append(.show(apps, center))
    }

    func setHighlight(_ direction: MenuDirection?) {
        calls.append(.setHighlight(direction))
    }

    func hide() {
        calls.append(.hide)
    }
}

/// Answers every pick request with `result` and counts the requests.
@MainActor
final class FakeApplicationPicker: ApplicationPicker {
    var result: ApplicationPickResult
    private(set) var requests = 0

    init(result: ApplicationPickResult = .cancelled) {
        self.result = result
    }

    func pickApplication(completion: @escaping @MainActor (ApplicationPickResult) -> Void) {
        requests += 1
        completion(result)
    }
}

/// Records the apps it is asked to launch.
@MainActor
final class RecordingAppLauncher: AppLauncher {
    private(set) var launched: [LauncherApp] = []

    func launch(_ app: LauncherApp) {
        launched.append(app)
    }
}
