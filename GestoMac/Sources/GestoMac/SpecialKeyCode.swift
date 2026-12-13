import Carbon.HIToolbox
import CoreGraphics
import GestoCore

/// Layout-independent virtual key codes, glyphs and event flags of `SpecialKey` (issue #76).
/// Carbon groups these codes as independent of the keyboard layout, so they are posted as they
/// are and never resolved through `UCKeyTranslate`.
enum SpecialKeyCode {
    /// Virtual key code of `key`: kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Tab,
    /// kVK_Space, kVK_Escape, kVK_PageUp, kVK_PageDown, kVK_Home, kVK_End, kVK_Delete (Backspace).
    static func keyCode(for key: SpecialKey) -> CGKeyCode {
        switch key {
        case .leftArrow: CGKeyCode(kVK_LeftArrow)
        case .rightArrow: CGKeyCode(kVK_RightArrow)
        case .upArrow: CGKeyCode(kVK_UpArrow)
        case .downArrow: CGKeyCode(kVK_DownArrow)
        case .tab: CGKeyCode(kVK_Tab)
        case .space: CGKeyCode(kVK_Space)
        case .escape: CGKeyCode(kVK_Escape)
        case .pageUp: CGKeyCode(kVK_PageUp)
        case .pageDown: CGKeyCode(kVK_PageDown)
        case .home: CGKeyCode(kVK_Home)
        case .end: CGKeyCode(kVK_End)
        case .backspace: CGKeyCode(kVK_Delete)
        }
    }

    /// Inverse of `keyCode(for:)`; `nil` for every other code (letters, Return, forward delete, keypad, F-keys).
    static func specialKey(forKeyCode keyCode: CGKeyCode) -> SpecialKey? {
        SpecialKey.allCases.first { self.keyCode(for: $0) == keyCode }
    }

    /// Glyph shown for `key` in shortcut text: "←" "→" "↑" "↓" "⇥" "␣" "⎋" "⇞" "⇟" "↖" "↘".
    static func glyph(for key: SpecialKey) -> String {
        switch key {
        case .leftArrow: "←"
        case .rightArrow: "→"
        case .upArrow: "↑"
        case .downArrow: "↓"
        case .tab: "⇥"
        case .space: "␣"
        case .escape: "⎋"
        case .pageUp: "⇞"
        case .pageDown: "⇟"
        case .home: "↖"
        case .end: "↘"
        case .backspace: "⌫"
        }
    }

    /// Flags real keyboards set on these keys: arrows `[.maskNumericPad, .maskSecondaryFn]`,
    /// Page Up/Down, Home and End `[.maskSecondaryFn]`, Tab, Space and Escape `[]`.
    static func implicitFlags(for key: SpecialKey) -> CGEventFlags {
        switch key {
        case .leftArrow, .rightArrow, .upArrow, .downArrow: [.maskNumericPad, .maskSecondaryFn]
        case .pageUp, .pageDown, .home, .end: .maskSecondaryFn
        case .tab, .space, .escape, .backspace: []
        }
    }
}
