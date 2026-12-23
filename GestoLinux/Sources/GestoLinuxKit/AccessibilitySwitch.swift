/// The accessibility services of the desktop account, `IsEnabled` of `org.a11y.Status` (issue #336). Browsers build
/// their tree for AT-SPI only when it is on, and the website list needs that tree.
public protocol AccessibilityStatusBus {
    /// `nil` if the bus does not answer.
    func isEnabled() -> Bool?
    /// Whether a screen reader runs, `nil` if the bus does not answer. Only read: Gesto never sets that value.
    func isScreenReaderRunning() -> Bool?
    /// `false` if the value could not be set (or the call did not answer in time: the value may be set all the same,
    /// which is why `isEnabled()` is read again after it).
    func setEnabled(_ value: Bool) -> Bool
}

/// The file that says: Gesto switched the services on, so Gesto switches them off again, and nobody else's setting.
public protocol AccessibilityStateStore {
    var exists: Bool { get }
    func create() -> Bool
    func remove() -> Bool
}

/// Switching the services on for the website list, and back. Pure, so the order of the steps and every failure are
/// tested with fakes, never on the real bus. Only `IsEnabled` is ever set: `ScreenReaderEnabled` tells apps that a
/// screen reader runs, which is not true for Gesto, and is never set. It is read once before the services are turned
/// off again: if a screen reader runs, the services stay on, because the screen reader needs them.
public enum AccessibilitySwitch {
    public enum Preparation: Equatable, Sendable {
        /// They are on already, for whatever reason: nothing is changed and nothing is asked.
        case alreadyOn
        /// They are off: the switch asks the user first.
        case needsConfirmation
        /// The bus does not answer.
        case unavailable
    }

    public enum Outcome: Equatable, Sendable {
        case enabled
        /// They came on while the question was open: they are not Gesto's, no file was made, nothing was written.
        case wasAlreadyOn
        case failed
    }

    public enum Reset: Equatable, Sendable {
        /// Gesto did not switch them on: they stay as they are.
        case nothingToReset
        case reset
        /// A screen reader runs: they stay on, and the file is removed, so Gesto never turns them off later.
        case leftOnForScreenReader
        /// Not reset (or the file could not be removed); the file is kept for the next try where it is.
        case failed
    }

    /// What the switch has to do before it goes on. Changes nothing.
    public static func prepare(bus: some AccessibilityStatusBus) -> Preparation {
        switch bus.isEnabled() {
        case true?: .alreadyOn
        case false?: .needsConfirmation
        case nil: .unavailable
        }
    }

    /// After the yes of the user: the state file first, then the value. A value that cannot be set takes the file
    /// back, so the file never says more than what is so.
    public static func enable(bus: some AccessibilityStatusBus, store: some AccessibilityStateStore) -> Outcome {
        // The user may have taken a while: look again. What is on by now is not Gesto's to remember or to turn off.
        switch bus.isEnabled() {
        case true?: return .wasAlreadyOn
        case nil: return .failed
        case false?: break
        }
        guard store.create() else { return .failed }
        guard bus.setEnabled(true) else {
            // The call may have failed although the value is set (it timed out): the bus says what is so. Only a value
            // read as off takes the file back; one that cannot be read keeps it, as the switch cannot tell.
            switch bus.isEnabled() {
            case true?: return .enabled
            case false?:
                _ = store.remove()
                return .failed
            case nil: return .failed
            }
        }
        return .enabled
    }

    /// Switching off: only if Gesto switched them on, which the file says, and not while a screen reader runs (or
    /// cannot be told). Value first, then the file, and the file only goes once the value is read as off: a call that
    /// ran out of time may or may not have taken effect.
    public static func resetIfOurs(bus: some AccessibilityStatusBus, store: some AccessibilityStateStore) -> Reset {
        guard store.exists else { return .nothingToReset }
        switch bus.isScreenReaderRunning() {
        case true?: return store.remove() ? .leftOnForScreenReader : .failed
        case nil: return .failed
        case false?: break
        }
        _ = bus.setEnabled(false)
        guard bus.isEnabled() == false else { return .failed }
        return store.remove() ? .reset : .failed
    }
}
