/// Why a recording did not produce a trigger (issue #281).
public enum TriggerRejection: Sendable, Equatable {
    /// A plain left click would delay every normal click, so it cannot be a trigger.
    case plainPrimaryButton
    /// The platform cannot replay this key, or the button has no trigger form.
    case unsupportedKey
}

/// Turns the next pointer, key or modifier input of the settings recorder into a trigger (issue #281).
/// Every result except `.recording` ends the recording. The platform layer maps its events to `Input`.
public struct TriggerRecorder: Sendable {
    public enum Input: Sendable, Equatable {
        case pointerDown(PointerButton, modifiers: PointerModifiers)
        /// `key` is `nil` when the platform cannot replay the key. `isCancelKey` marks Escape, which cancels.
        case keyDown(TriggerKey?, modifiers: PointerModifiers, isCancelKey: Bool)
        case modifiersChanged(PointerModifiers)
    }

    public enum Result: Sendable, Equatable {
        case recording
        case recorded(GestureTrigger)
        case rejected(TriggerRejection)
        case cancelled
    }

    /// Largest modifier set held since the recording started. A modifier-only trigger is recorded when all
    /// modifiers are released.
    private var peak: PointerModifiers = []

    public init() {}

    public mutating func handle(_ input: Input) -> Result {
        switch input {
        case .pointerDown(let button, let modifiers):
            guard let trigger = GestureTrigger(button: button, modifiers: modifiers) else {
                return button == .primary ? .rejected(.plainPrimaryButton) : .rejected(.unsupportedKey)
            }
            return .recorded(trigger)
        case .keyDown(let key, let modifiers, let isCancelKey):
            if isCancelKey { return .cancelled }
            guard let key else { return .rejected(.unsupportedKey) }
            return .recorded(GestureTrigger(key: key, modifiers: modifiers))
        case .modifiersChanged(let now):
            if !now.isEmpty {
                peak.formUnion(now)
                return .recording
            }
            guard !peak.isEmpty, let trigger = GestureTrigger(holding: peak) else { return .recording }
            return .recorded(trigger)
        }
    }
}
