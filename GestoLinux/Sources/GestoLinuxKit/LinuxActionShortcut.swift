import GestoCore

/// Linux shortcut per built-in action. `.control` stands for Ctrl.
public enum LinuxActionShortcut {
    /// `nil` for actions that have no Linux shortcut. The `switch` has no `default` on purpose, so a
    /// new `GestureAction` fails to compile until it is mapped here.
    public static func keys(for action: GestureAction) -> KeyCombination? {
        switch action {
        case .back: KeyCombination(special: .leftArrow, modifiers: .option)
        case .forward: KeyCombination(special: .rightArrow, modifiers: .option)
        case .undo: ctrl("z")
        case .redo: ctrl("z", .shift)
        case .closeWindow: ctrl("w")
        // Browsers and most tabbed apps on Linux use the same keys as on macOS, with Ctrl for ⌘.
        case .closeTab: ctrl("w")
        case .reopenTab: ctrl("t", .shift)
        case .newWindow: ctrl("n")
        case .save: ctrl("s")
        case .saveAs: ctrl("s", .shift)
        case .newFolder: ctrl("n", .shift)
        case .selectAll: ctrl("a")
        case .copy: ctrl("c")
        case .paste: ctrl("v")
        case .cut: ctrl("x")
        case .italic: ctrl("i")
        case .find: ctrl("f")
        // Quitting without a frontmost-app check is unsafe; the Mac layer guards it by process ID.
        case .quitApp: nil
        // Hiding an app has no common shortcut on Linux desktops.
        case .hideApp: nil
        // Handled by Gesto itself, not by a shortcut.
        case .openSettings, .openAppMenu, .openGestoSettings: nil
        // No equivalent key in `SpecialKey`, or the desktop environment defines it.
        case .rename, .toggleSidebar, .openHelp, .spotlight, .switchApp, .screenshot: nil
        }
    }

    /// Ctrl plus `key`. The force unwrap is safe: `.control` is always set and `key` is a supported letter.
    private static func ctrl(_ key: Character, _ extra: ShortcutModifiers = []) -> KeyCombination {
        KeyCombination(key: key, modifiers: extra.union(.control))!
    }
}
