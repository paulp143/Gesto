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
        log("testbed: stroke modifiers=\(stroke.modifiers.map(String.init).joined(separator: ",")) key=\(stroke.key)")
        return true
    }

    func close() {}
}
#endif
