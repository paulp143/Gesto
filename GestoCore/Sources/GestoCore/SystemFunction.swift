/// System functions offered as menu entries, not as gestures (issue #25). Raw values are the
/// names used in `menu.json`. The platform layer decides how each one is carried out.
public enum SystemFunction: String, Sendable, CaseIterable, Hashable {
    case volumeUp
    case volumeDown
    case toggleMute
    case brightnessUp
    case brightnessDown
    case missionControl
}
