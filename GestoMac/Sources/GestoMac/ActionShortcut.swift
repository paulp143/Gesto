import Carbon.HIToolbox
import CoreGraphics
import GestoCore

/// macOS keyboard shortcut of a `GestureAction`, identified by the character its key types
/// while ⌘ is held, so it can be resolved on any keyboard layout before posting.
struct ActionShortcut: Equatable {
    /// Characters whose key triggers the shortcut while ⌘ is held, in order of preference; the
    /// first one a keyboard layout can type wins. Usually one, e.g. "z" for both ⌘Z and ⌘⇧Z.
    let characters: [UniChar]
    /// Virtual key code on the US ANSI layout. Used when no key of the current layout types
    /// any of `characters` (e.g. "[" on German).
    let fallbackKeyCode: CGKeyCode
    /// Shortcut modifiers. Only `.maskCommand` and `.maskShift` are used.
    let modifiers: CGEventFlags

    /// Shortcut for `action`, or `nil` if the action has no keyboard shortcut on macOS.
    /// Exhaustive switch without `default`, so every new `GestureAction` needs an explicit decision.
    static func shortcut(for action: GestureAction) -> ActionShortcut? {
        switch action {
        case .back:
            ActionShortcut(
                // Finder and Safari localize Back to ⌘Ö on German keyboards, where "[" is not typable.
                characters: Array("[ö".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_LeftBracket),
                modifiers: [.maskCommand]
            )
        case .undo:
            ActionShortcut(
                characters: Array("z".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Z),
                modifiers: [.maskCommand]
            )
        case .redo:
            ActionShortcut(
                characters: Array("z".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Z),
                modifiers: [.maskCommand, .maskShift]
            )
        case .closeWindow:
            ActionShortcut(
                characters: Array("w".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_W),
                modifiers: [.maskCommand]
            )
        case .openSettings:
            ActionShortcut(
                characters: Array(",".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Comma),
                modifiers: [.maskCommand]
            )
        }
    }
}
