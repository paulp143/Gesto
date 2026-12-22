import GestoAgentProtocol

/// Names the app of a window the GNOME Shell reports. Wayland has no single `WM_CLASS`: the class, the instance, the
/// sandbox id and the GTK application id are candidates, in that order. Pure.
public enum ShellAppIdentity {
    /// The first candidate with a profile, else the first non-empty one; `nil` if the window names nothing.
    public static func identifier(_ window: ShellWindow, hasProfile: (String) -> Bool) -> String? {
        let candidates = [window.wmClass, window.instance, window.sandboxAppID, window.gtkAppID].filter { !$0.isEmpty }
        return candidates.first(where: hasProfile) ?? candidates.first
    }
}
