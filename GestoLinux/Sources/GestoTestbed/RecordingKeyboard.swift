#if os(Linux)
import GestoLinuxKit
import GestoLinuxSystem

/// Writes every shortcut as a line instead of typing it.
@MainActor
final class RecordingKeyboard: KeyStrokeSink {
    private let log: @Sendable (String) -> Void

    init(log: @escaping @Sendable (String) -> Void) {
        self.log = log
    }

    func send(_ stroke: LinuxKeyStroke) -> Bool {
        // A key without Ctrl, Alt or Super types text, which may be what was selected: its code is not written.
        guard stroke.modifiers.contains(where: { $0 != LinuxKeyCode.leftShift && $0 != LinuxKeyCode.rightAlt }) else {
            log("testbed: typed key")
            return true
        }
        log("testbed: stroke modifiers=\(stroke.modifiers.map(String.init).joined(separator: ",")) key=\(stroke.key)")
        return true
    }

    func close() {}
}
#endif
