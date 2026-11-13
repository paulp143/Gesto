/// Platform-independent action triggered by a gesture.
///
/// The platform layer (e.g. GestoMac) maps each action to a concrete implementation such as a
/// keyboard shortcut. Raw values are stable identifiers for future JSON profiles.
public enum GestureAction: String, Sendable, Codable, CaseIterable {
    case back
    case forward
    case undo
    case redo
    case closeWindow
    case openSettings
}
