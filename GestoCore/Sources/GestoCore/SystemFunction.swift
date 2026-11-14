/// Global system functions the user binds to own gestures in the settings (issue #25). They have
/// no default gestures. Raw values are stable keys in `GestoSettings.systemFunctionGestures`;
/// never rename them. The platform layer decides how each one is carried out.
public enum SystemFunction: String, Sendable, CaseIterable, Hashable {
    case volumeUp
    case volumeDown
    case toggleMute
    case brightnessUp
    case brightnessDown
    case missionControl
}
