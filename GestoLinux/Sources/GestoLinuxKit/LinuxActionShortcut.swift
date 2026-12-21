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
        // Search menu: handled by Gesto itself (#230), no key.
        case .searchMenu: nil
        // Function menu: handled by Gesto itself (#318), no key.
        case .appFunctionMenu: nil
        // No equivalent key in `SpecialKey`, or the desktop environment defines it.
        case .rename, .toggleSidebar, .openHelp, .spotlight, .switchApp, .screenshot: nil
        }
    }

    /// Ctrl plus `key`. The force unwrap is safe: `.control` is always set and `key` is a supported letter.
    private static func ctrl(_ key: Character, _ extra: ShortcutModifiers = []) -> KeyCombination {
        KeyCombination(key: key, modifiers: extra.union(.control))!
    }
}

/// evdev key per system function (issue #168). The `switch` has no `default`, so a new
/// `SystemFunction` fails to compile until it is mapped here.
public enum LinuxSystemFunctionKey {
    public static func code(for function: SystemFunction) -> UInt16? {
        switch function {
        case .volumeUp: LinuxKeyCode.volumeUp
        case .volumeDown: LinuxKeyCode.volumeDown
        case .toggleMute: LinuxKeyCode.mute
        case .playPause: LinuxKeyCode.playPause
        case .brightnessUp: LinuxKeyCode.brightnessUp
        case .brightnessDown: LinuxKeyCode.brightnessDown
        // Linux desktops have no common key for an overview of all windows.
        case .missionControl: nil
        }
    }
}

/// Global defaults on Linux (issue #170): `ActionMap.globalDefaults` without the actions Linux cannot
/// perform, so the help bar and the HUD never offer a gesture that does nothing.
public enum LinuxActionMap {
    public static let defaults = ActionMap(
        ActionMap.globalDefaults.bindings.filter { isPerformable(.builtIn($0.value)) },
        systemBindings: ActionMap.globalDefaults.systemBindings.filter { isPerformable(.system($0.value)) },
        appBindings: [:]
    )

    /// `true` if Linux can perform `action`: a shortcut, a system key, or handled by Gesto itself.
    public static func isPerformable(_ action: BoundAction) -> Bool {
        switch action {
        case .builtIn(.openGestoSettings): true
        case .builtIn(.searchMenu): true
        case .builtIn(.appFunctionMenu): true
        case .builtIn(let builtIn): LinuxActionShortcut.keys(for: builtIn) != nil
        case .system(let function): LinuxSystemFunctionKey.code(for: function) != nil
        case .custom(let custom): LinuxKeyStroke(custom.keys) != nil
        case .activateApp: false
        }
    }
}
