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
    /// A write that failed halfway could have left a modifier pressed, so all keys of the stroke are
    /// released (best effort). Returns whether the write succeeded so the caller can log it.
    @discardableResult
    public func send(_ stroke: LinuxKeyStroke) -> Bool {
        if device.write(stroke.events) { return true }
        _ = device.write(stroke.releaseEvents)
        return false
    }

    /// Releases the modifiers, then destroys the device.
    public func close() {
        _ = device.write(LinuxKeyStroke.releaseAllModifiersEvents)
        device.destroy()
    }
}
#endif
