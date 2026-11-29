import GestoCore

/// Performs Gesto actions on Linux by sending key strokes through a virtual keyboard.
///
/// No deferral is needed (unlike macOS): the reader thread reports a stroke end only after the
/// batch that contained it was written to the mouse twin, so the key strokes cannot overtake the
/// button-up.
@MainActor
public final class LinuxShortcutActionPerformer: GestureActionPerformer {
    /// Layout for printable keys; updated by the daemon when the XKB layout changes (issue #170).
    public var layout: LinuxKeyboardLayout = .us

    /// Writes a stroke to the virtual keyboard; `false` if the write failed or no keyboard exists.
    private let send: @MainActor (LinuxKeyStroke) -> Bool
    private let openGestoSettings: @MainActor () -> Void
    /// Called after a failed `send`, so the user learns that a gesture was lost (issue #168).
    private let onSendFailure: @MainActor () -> Void
    private let log: @MainActor (String) -> Void

    public init(
        send: @escaping @MainActor (LinuxKeyStroke) -> Bool,
        openGestoSettings: @escaping @MainActor () -> Void,
        onSendFailure: @escaping @MainActor () -> Void,
        log: @escaping @MainActor (String) -> Void
    ) {
        self.send = send
        self.openGestoSettings = openGestoSettings
        self.onSendFailure = onSendFailure
        self.log = log
    }

    public func perform(_ action: BoundAction) {
        switch action {
        case .builtIn(.openGestoSettings):
            openGestoSettings()
        case .builtIn(let builtIn):
            guard let keys = LinuxActionShortcut.keys(for: builtIn), let stroke = LinuxKeyStroke(keys, layout: layout) else {
                log("\(builtIn) is not supported on Linux")
                return
            }
            sendChecked(stroke)
        case .custom(let custom):
            guard let stroke = LinuxKeyStroke(custom.keys, layout: layout) else {
                log("shortcut of \"\(custom.title)\" has no Linux key code")
                return
            }
            sendChecked(stroke)
        case .system(let function):
            guard let code = LinuxSystemFunctionKey.code(for: function) else {
                log("\(function) is not supported on Linux")
                return
            }
            sendChecked(LinuxKeyStroke(rawKey: code))
        case .activateApp:
            log("\(action) is not supported on Linux")
        }
    }

    private func sendChecked(_ stroke: LinuxKeyStroke) {
        if !send(stroke) {
            onSendFailure()
        }
    }
}
