import GestoCore

/// The choices of the trigger dropdown on Linux (issue #282): the five presets, then the custom entry, which opens
/// the recorder. Pure, so the dropdown logic is tested without GTK.
public enum TriggerPaneModel {
    /// Index of the custom entry, after the five presets.
    public static let customIndex = GestureTrigger.presets.count

    public static func dropdownItems() -> [String] {
        GestureTrigger.presets.map(LinuxTriggerPresentation.displayName) + [LinuxTriggerPresentation.customChoiceTitle]
    }

    /// The dropdown index of `trigger`: its preset position, or the custom entry for any other trigger.
    public static func selectedIndex(for trigger: GestureTrigger) -> Int {
        GestureTrigger.presets.firstIndex(of: trigger) ?? customIndex
    }

    /// The preset at a dropdown index; `nil` for the custom entry.
    public static func preset(at index: Int) -> GestureTrigger? {
        guard GestureTrigger.presets.indices.contains(index) else { return nil }
        return GestureTrigger.presets[index]
    }

    public static func summary(_ trigger: GestureTrigger) -> String {
        LinuxTriggerPresentation.summary(trigger)
    }

    /// Warnings for the trigger on Linux, one line each; empty texts are left out.
    public static func warnings(_ trigger: GestureTrigger, session: LinuxSession = .x11) -> [String] {
        var lines = TriggerConflicts.conflicts(for: trigger, on: .linux, isTypingKey: LinuxTriggerMapping.isTypingKey)
            .map(LinuxTriggerPresentation.message)
        if session == .gnomeWayland || session == .wayland, LinuxTriggerMapping.isOffered(trigger, session: session) {
            lines.append(LinuxTriggerPresentation.waylandSingleModifierWarning(trigger) ?? "")
        }
        return lines.filter { !$0.isEmpty }
    }
}
