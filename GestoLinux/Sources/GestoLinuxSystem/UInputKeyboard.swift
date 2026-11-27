#if os(Linux)
import GestoLinuxKit

/// Virtual uinput keyboard that sends Gesto's shortcuts.
@MainActor
public final class UInputKeyboard {
    private let device: UInputDevice

    /// Creates the virtual keyboard. Needs write access to `/dev/uinput`.
    public init() throws(UInputError) {
        device = try UInputDevice.makeKeyboard()
    }

    /// Sends `stroke` with a single write. A failed write loses the gesture; the pointer is unaffected.
    /// Returns whether the write succeeded so the caller can log it.
    @discardableResult
    public func send(_ stroke: LinuxKeyStroke) -> Bool {
        device.write(stroke.events)
    }

    public func close() {
        device.destroy()
    }
}
#endif
