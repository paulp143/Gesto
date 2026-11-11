/// User-selectable way to start and end gesture mode.
///
/// Raw values are stable identifiers for future settings. Only one trigger exists for now;
/// further variants (e.g. modifier key + drag) are added as new cases.
public enum GestureTrigger: String, Sendable, Codable, CaseIterable {
    /// Hold the secondary (right) button and drag. On trackpads: two-finger click and drag.
    case secondaryButtonDrag

    /// `true` if `event` belongs to this trigger, i.e. it starts, continues or ends a stroke.
    public func matches(_ event: PointerEvent) -> Bool {
        switch self {
        case .secondaryButtonDrag:
            event.button == .secondary
        }
    }
}
