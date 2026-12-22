/// The accessibility services of the desktop account, `IsEnabled` of `org.a11y.Status` (issue #336). Browsers build
/// their tree for AT-SPI only when it is on, and the website list needs that tree.
public protocol AccessibilityStatusBus {
    /// `nil` if the bus does not answer.
    func isEnabled() -> Bool?
    /// `false` if the value could not be set.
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
/// screen reader runs, which is not true, and is never touched.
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
        case failed
    }

    public enum Reset: Equatable, Sendable {
        /// Gesto did not switch them on: they stay as they are.
        case nothingToReset
        case reset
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
        guard store.create() else { return .failed }
        guard bus.setEnabled(true) else {
            _ = store.remove()
            return .failed
        }
        return .enabled
    }

    /// Switching off: only if Gesto switched them on, which the file says. Value first, then the file.
    public static func resetIfOurs(bus: some AccessibilityStatusBus, store: some AccessibilityStateStore) -> Reset {
        guard store.exists else { return .nothingToReset }
        guard bus.setEnabled(false) else { return .failed }
        return store.remove() ? .reset : .failed
    }
}
