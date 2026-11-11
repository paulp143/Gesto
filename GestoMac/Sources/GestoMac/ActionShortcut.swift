import Carbon.HIToolbox
import CoreGraphics
import GestoCore

/// macOS keyboard shortcut of a `GestureAction`, identified by the character its key types
/// while ⌘ is held, so it can be resolved on any keyboard layout before posting.
struct ActionShortcut: Equatable {
    /// UTF-16 code unit the key types with ⌘ held, e.g. "z" for both ⌘Z and ⌘⇧Z.
    let character: UniChar
    /// Virtual key code on the US ANSI layout. Used when no key of the current layout types
    /// `character` (e.g. "[" on German).
    let fallbackKeyCode: CGKeyCode
    /// Shortcut modifiers. Only `.maskCommand` and `.maskShift` are used.
    let modifiers: CGEventFlags

    /// Shortcut for `action`, or `nil` if the action has no keyboard shortcut on macOS.
    /// Exhaustive switch without `default`, so every new `GestureAction` needs an explicit decision.
    static func shortcut(for action: GestureAction) -> ActionShortcut? {
        switch action {
        case .back:
            ActionShortcut(
                character: UniChar(UInt8(ascii: "[")),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_LeftBracket),
                modifiers: [.maskCommand]
            )
        case .undo:
            ActionShortcut(
                character: UniChar(UInt8(ascii: "z")),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Z),
                modifiers: [.maskCommand]
            )
        case .redo:
            ActionShortcut(
                character: UniChar(UInt8(ascii: "z")),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Z),
                modifiers: [.maskCommand, .maskShift]
            )
        case .closeWindow:
            ActionShortcut(
                character: UniChar(UInt8(ascii: "w")),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_W),
                modifiers: [.maskCommand]
            )
        case .openSettings:
            ActionShortcut(
                character: UniChar(UInt8(ascii: ",")),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Comma),
                modifiers: [.maskCommand]
            )
        }
    }
}
