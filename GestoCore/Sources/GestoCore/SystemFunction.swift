/// Global system functions that can be bound to gestures in the settings (issue #25, #72, #78).
/// Raw values are stable keys in `ActionReference.system` and serialized
/// binding overrides; never rename them. The platform layer decides how each one is carried out.
public enum SystemFunction: String, Sendable, CaseIterable, Hashable {
    case volumeUp
    case volumeDown
    case toggleMute
    case brightnessUp
    case brightnessDown
    case missionControl
    case playPause
}
