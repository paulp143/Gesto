/// A key chosen as trigger (issue #281). `code` is platform-native: macOS virtual key code, Linux evdev `KEY_*` code.
public struct TriggerKey: Sendable, Hashable {
    public let code: UInt16
    /// Display only, 1...32 characters, captured at recording time.
    public let label: String

    public static let maximumLabelLength = 32

    /// `nil` for `TriggerKeyInput.unidentifiedKeyCode` or an empty label; longer labels are truncated.
    public init?(code: UInt16, label: String) {
        guard code != TriggerKeyInput.unidentifiedKeyCode, !label.isEmpty else { return nil }
        self.code = code
        self.label = String(label.prefix(Self.maximumLabelLength))
    }
}

/// Key events fed into `StrokeTracker` for key triggers (issue #281).
public enum TriggerKeyInput: Sendable, Equatable {
    case keyDown(code: UInt16, modifiers: PointerModifiers, isRepeat: Bool)
    case keyUp(code: UInt16)
    case modifiersChanged(PointerModifiers)

    /// Code for a key the platform layer did not identify; it never matches a trigger.
    public static let unidentifiedKeyCode: UInt16 = .max
}
