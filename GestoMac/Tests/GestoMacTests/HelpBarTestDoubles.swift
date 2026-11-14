import Foundation

@MainActor
final class RecordingHelpBarSurface: HelpBarSurface {
    enum Call: Equatable {
        case show([String])
        case hide
    }

    var calls: [Call] = []

    func show(_ lines: [String]) {
        calls.append(.show(lines))
    }

    func hide() {
        calls.append(.hide)
    }
}

@MainActor
final class FakeMouseDownMonitor: MouseDownMonitor {
    private(set) var starts = 0
    private(set) var stops = 0
    var failsToStart = false
    private var handler: (@MainActor () -> Void)?

    func start(_ onMouseDown: @escaping @MainActor () -> Void) -> Bool {
        starts += 1
        handler = onMouseDown
        return !failsToStart
    }

    func stop() {
        stops += 1
        handler = nil
    }

    /// Calls the current handler, if any.
    func simulateMouseDown() {
        handler?()
    }
}
