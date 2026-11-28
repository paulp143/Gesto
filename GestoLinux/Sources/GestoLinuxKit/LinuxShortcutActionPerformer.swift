import GestoCore

/// Performs Gesto actions on Linux by sending key strokes through a virtual keyboard.
///
/// No deferral is needed (unlike macOS): the reader thread reports a stroke end only after the
/// batch that contained it was written to the mouse twin, so the key strokes cannot overtake the
/// button-up.
@MainActor
public final class LinuxShortcutActionPerformer: GestureActionPerformer {
    private let send: @MainActor (LinuxKeyStroke) -> Void
    private let log: @MainActor (String) -> Void

    public init(
        send: @escaping @MainActor (LinuxKeyStroke) -> Void,
        log: @escaping @MainActor (String) -> Void
    ) {
        self.send = send
        self.log = log
    }

    public func perform(_ action: BoundAction) {
        switch action {
        case .builtIn(let builtIn):
            guard let keys = LinuxActionShortcut.keys(for: builtIn), let stroke = LinuxKeyStroke(keys) else {
                log("\(builtIn) is not supported on Linux")
                return
            }
            send(stroke)
        case .custom(let custom):
            guard let stroke = LinuxKeyStroke(custom.keys) else {
                log("shortcut of \"\(custom.title)\" has no Linux key code")
                return
            }
            send(stroke)
        case .system, .activateApp:
            log("\(action) is not supported on Linux")
        }
    }
}
